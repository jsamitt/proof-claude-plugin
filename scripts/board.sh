#!/usr/bin/env bash
# ============================================================================
# board.sh — GitHub Projects helper for the Proof harness.
#
# Every value comes from .claude/harness.json. Nothing here knows the name of
# any project, field or stage.
#
#   source scripts/board.sh
#   board_init                      # resolve project from board.name
#   ITEM=$(board_item 14)           # item id, adding the issue if needed
#   board_set "$ITEM" "In Dev"      # set board.field to a stage value
#   board_archive "$ITEM"           # off the board (closed without shipping)
#
# Every function returns non-zero and prints to stderr on failure rather than
# exiting — board bookkeeping must never kill a run that is doing real work.
# ============================================================================

PROOF_CFG="${PROOF_CFG:-.claude/harness.json}"

_cfg() {  # _cfg <dotted.path> [default]
  python3 -c '
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    print(sys.argv[3] if len(sys.argv) > 3 else ""); sys.exit(0)
for k in sys.argv[2].split("."):
    if isinstance(d, dict) and k in d and d[k] is not None:
        d = d[k]
    else:
        print(sys.argv[3] if len(sys.argv) > 3 else ""); sys.exit(0)
print(d if not isinstance(d, (dict, list)) else json.dumps(d))
' "$PROOF_CFG" "$1" "${2-}" 2>/dev/null
}

board_enabled() { [ "$(_cfg board.enabled false)" = "True" ] || [ "$(_cfg board.enabled false)" = "true" ]; }

# ---------------------------------------------------------------------------
# Claude's cloud sessions reach GitHub through a proxy that refuses GraphQL,
# and GitHub Projects (the board) exists only in GraphQL — as do `gh issue` and
# `gh pr`. No token gets around it. Say exactly that, rather than a generic
# "not authenticated", so a scheduled run can report the board as owed.
# ---------------------------------------------------------------------------
PROOF_BOARD_CLOUD_MSG="board: GitHub's board can't be reached from a Claude cloud session (GitHub's proxy there blocks it). Nothing is lost: the next /proof-plan or /proof-release on your own computer catches the board up."
# The docs (cloud-environments, "GitHub proxy") give the refusal as a 403 whose message
# starts "GitHub GraphQL is not available from Claude Code sessions". Matched loosely, in
# case the wording shifts: GraphQL plus "Claude Code" or "not available".
_board_cloud_blocked() {
  printf '%s' "$1" | grep -qi 'graphql' && printf '%s' "$1" | grep -qiE 'claude code|not available'
}

# ---------------------------------------------------------------------------
# board_init — resolve PROOF_PROJECT_NUMBER / _ID / _OWNER / _FIELD
# ---------------------------------------------------------------------------
board_init() {
  [ -f "$PROOF_CFG" ] || { echo "board: no $PROOF_CFG — run /proof-init first" >&2; return 1; }
  board_enabled || { echo "board: disabled in config (labels still apply)" >&2; return 1; }

  local name; name="$(_cfg board.name)"
  [ -n "$name" ] || { echo "board: board.name not set in $PROOF_CFG" >&2; return 1; }

  local err
  err="$(mktemp)"
  PROOF_REPO="$(gh repo view --json nameWithOwner -q '.nameWithOwner' 2>"$err")"
  PROOF_PROJECT_OWNER="${PROOF_REPO%%/*}"
  if [ -z "$PROOF_REPO" ]; then
    if _board_cloud_blocked "$(cat "$err")"; then echo "$PROOF_BOARD_CLOUD_MSG" >&2
    else echo "board: not a GitHub repo, or gh not authenticated" >&2; fi
    rm -f "$err"; return 1
  fi

  local match
  match="$(gh project list --owner "$PROOF_PROJECT_OWNER" --format json 2>"$err" \
    | python3 -c '
import json, sys
name = sys.argv[1]
hits = [p for p in json.load(sys.stdin).get("projects", []) if p.get("title") == name]
if len(hits) == 1:
    print(hits[0]["number"], hits[0]["id"])
elif len(hits) > 1:
    sys.stderr.write("board: %d projects titled %r — rename so it is unique\n" % (len(hits), name))
' "$name" 2>&1)" || true

  if _board_cloud_blocked "$(cat "$err")"; then
    rm -f "$err"; echo "$PROOF_BOARD_CLOUD_MSG" >&2; return 1
  fi
  rm -f "$err"

  case "$match" in
    board:*) echo "$match" >&2; return 1 ;;
    "") echo "board: no project titled '$name' — run scripts/setup-board.sh" >&2; return 1 ;;
  esac
  # Anything but "<number> <id>" is an error gh or python printed (a missing
  # read:project scope, say): never carry it on as a project number.
  case "${match%% *}" in
    ''|*[!0-9]*) echo "board: cannot list projects for $PROOF_PROJECT_OWNER — check gh auth status (needs the project scope)" >&2; return 1 ;;
  esac

  PROOF_PROJECT_NUMBER="${match%% *}"
  PROOF_PROJECT_ID="${match##* }"
  PROOF_FIELD="$(_cfg board.field Status)"
  export PROOF_REPO PROOF_PROJECT_OWNER PROOF_PROJECT_NUMBER PROOF_PROJECT_ID PROOF_FIELD
}

# ---------------------------------------------------------------------------
# board_item <issue-number> — print the item id, adding the issue if absent
# ---------------------------------------------------------------------------
board_item() {
  local n="$1" id
  [ -n "${PROOF_PROJECT_NUMBER:-}" ] || { echo "board: call board_init first" >&2; return 1; }

  id="$(gh project item-list "$PROOF_PROJECT_NUMBER" --owner "$PROOF_PROJECT_OWNER" \
        --limit 1000 --format json 2>/dev/null \
    | python3 -c '
import json, sys
n, repo = int(sys.argv[1]), sys.argv[2]
for i in json.load(sys.stdin).get("items", []):
    c = i.get("content") or {}
    # A board can hold issues from several repositories: match this repository.
    if c.get("number") == n and (not repo or ("/" + repo + "/issues/") in (c.get("url") or "")):
        print(i["id"]); break
' "$n" "${PROOF_REPO:-}" 2>/dev/null)"

  if [ -z "$id" ]; then
    local url
    url="$(gh issue view "$n" --json url -q '.url' 2>/dev/null)" || {
      echo "board: issue #$n not found" >&2; return 1; }
    id="$(gh project item-add "$PROOF_PROJECT_NUMBER" --owner "$PROOF_PROJECT_OWNER" \
          --url "$url" --format json -q '.id' 2>/dev/null)" || {
      echo "board: could not add issue #$n to the board" >&2; return 1; }
  fi

  echo "$id"
}

# ---------------------------------------------------------------------------
# board_set <item-id> <option-name> — set board.field to a stage value
# ---------------------------------------------------------------------------
board_set() {
  local item="$1" option="$2" fields field_id option_id
  [ -n "${PROOF_PROJECT_NUMBER:-}" ] || { echo "board: call board_init first" >&2; return 1; }

  fields="$(gh project field-list "$PROOF_PROJECT_NUMBER" --owner "$PROOF_PROJECT_OWNER" \
            --format json 2>/dev/null)" || { echo "board: cannot read fields" >&2; return 1; }

  read -r field_id option_id <<<"$(printf '%s' "$fields" | python3 -c '
import json, sys
fname, oname = sys.argv[1], sys.argv[2]
for f in json.load(sys.stdin).get("fields", []):
    if f.get("name") == fname:
        for o in f.get("options", []):
            if o.get("name") == oname:
                print(f["id"], o["id"]); raise SystemExit
        sys.stderr.write("board: field %r has no option %r\n" % (fname, oname)); raise SystemExit(1)
sys.stderr.write("board: no field named %r\n" % fname); raise SystemExit(1)
' "$PROOF_FIELD" "$option" 2>&1)" || return 1

  [ -n "$field_id" ] && [ -n "$option_id" ] || { echo "board: could not resolve '$option'" >&2; return 1; }

  gh project item-edit --project-id "$PROOF_PROJECT_ID" --id "$item" \
    --field-id "$field_id" --single-select-option-id "$option_id" >/dev/null 2>&1 \
    || { echo "board: failed to set '$option'" >&2; return 1; }
}

# ---------------------------------------------------------------------------
# board_archive <item-id> — take an item off the board without deleting it.
# For issues closed without shipping (duplicate, superseded, not planned):
# GitHub's "Item closed" workflow would otherwise file them under the last
# stage as if they had shipped. Undo with: gh project item-archive --undo
# ---------------------------------------------------------------------------
board_archive() {
  local item="$1"
  [ -n "${PROOF_PROJECT_NUMBER:-}" ] || { echo "board: call board_init first" >&2; return 1; }
  [ -n "$item" ] || { echo "board: no item to archive" >&2; return 1; }

  gh project item-archive "$PROOF_PROJECT_NUMBER" --owner "$PROOF_PROJECT_OWNER" \
    --id "$item" >/dev/null 2>&1 \
    || { echo "board: failed to archive item $item" >&2; return 1; }
}

# ---------------------------------------------------------------------------
# board_stage <key> — map a config stage key to its display name
#   board_stage in_dev  ->  "In Dev"
# ---------------------------------------------------------------------------
board_stage() { _cfg "board.stages.$1"; }

# ---------------------------------------------------------------------------
# board_reconcile — puts the board right after changes made elsewhere: a merge
# on GitHub, or a cloud run that could not reach the board. Run by /proof-plan
# and /proof-release on the developer's computer. Reports each change on stderr.
#
#   1. In Review -> Shipped for an issue closed as completed (the "Pull request
#      merged" workflow's backstop: it may be off, or a PR merged without
#      "Closes #n").
#   2. Off the board: any issue closed without shipping (not planned or
#      duplicate) still on it. GitHub's "Item closed" workflow files those
#      under Shipped as if they were built; a cloud run cannot archive them.
#   3. Retros: a closed retro comes off the board; an open one missing from it
#      goes on. A scheduled retro can do neither from the cloud.
#
# Close reasons come back from gh in capitals (COMPLETED, NOT_PLANNED,
# DUPLICATE); compare them that way. Only stage names from the config are set,
# through board_set, which resolves each option's existing ID.
# Safe to call from any board-touching skill; a no-op when nothing is owed.
# ---------------------------------------------------------------------------
board_reconcile() {
  [ -n "${PROOF_PROJECT_NUMBER:-}" ] || { echo "board: call board_init first" >&2; return 1; }
  local in_review shipped repo items closed retro closed_retros fails undo n
  in_review="$(board_stage in_review)"; shipped="$(board_stage shipped)"
  [ -n "$in_review" ] && [ -n "$shipped" ] || { echo "board: in_review/shipped stage not configured" >&2; return 1; }
  repo="${PROOF_REPO:-}"
  [ -n "$repo" ] || repo="$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null)"
  [ -n "$repo" ] || { echo "board: cannot tell which repository this is" >&2; return 1; }
  retro=proof-retro   # Proof's own label, created by setup-board.sh

  items="$(gh project item-list "$PROOF_PROJECT_NUMBER" --owner "$PROOF_PROJECT_OWNER" \
      --limit 1000 --format json 2>/dev/null)" || { echo "board: cannot list board items" >&2; return 1; }
  # A close with no recorded reason (older issues) counts as completed.
  closed="$(gh issue list --state closed --limit 1000 --json number,stateReason \
      -q '.[] | "\(.number) \(.stateReason // "COMPLETED")"' 2>/dev/null)" \
    || { echo "board: cannot list closed issues" >&2; return 1; }
  closed_retros="$(gh issue list --state closed --label "$retro" --limit 1000 --json number \
      -q '.[].number' 2>/dev/null)" || { echo "board: cannot list closed retros" >&2; return 1; }
  closed_retros=" $(printf '%s' "$closed_retros" | tr '\n' ' ') "
  n="$(printf '%s\n' "$closed" | grep -c .)"
  [ "$n" -ge 1000 ] && echo "board: 1000+ closed issues; only the newest 1000 were checked" >&2

  # Loops run in pipeline subshells: failures are counted in a file.
  fails="$(mktemp)"
  undo="gh project item-archive $PROOF_PROJECT_NUMBER --owner $PROOF_PROJECT_OWNER --undo --id"

  # item-id <tab> number <tab> stage, for this repository's issues only. gh keys
  # each field by its name in lower case, so read the configured field.
  printf '%s' "$items" | python3 -c '
import json, sys
repo, field = sys.argv[1], sys.argv[2].lower()
for it in json.load(sys.stdin).get("items", []):
    c = it.get("content") or {}
    if c.get("type") != "Issue" or not c.get("number"):
        continue
    if ("/" + repo + "/issues/") not in (c.get("url") or ""):
        continue
    print("%s\t%s\t%s" % (it["id"], c["number"], it.get(field) or ""))
' "$repo" "${PROOF_FIELD:-Status}" | while IFS=$'\t' read -r iid num status; do
      reason="$(printf '%s\n' "$closed" | awk -v n="$num" '$1 == n { r = toupper($2); print (r == "" ? "COMPLETED" : r); exit }')"
      [ -n "$reason" ] || continue                       # still open
      case "$closed_retros" in *" $num "*) reason=RETRO ;; esac
      # Worded outside the case: bash 3.2 misparses $(...) inside a case branch.
      why="$(printf '%s' "$reason" | tr 'A-Z_' 'a-z ')"
      case "$reason" in
        RETRO|NOT_PLANNED|DUPLICATE)
          if board_archive "$iid"; then
            echo "board: #$num off the board (closed: $why) — undo: $undo $iid" >&2
          else echo x >> "$fails"; fi ;;
        *)  # COMPLETED
          if [ "$status" = "$in_review" ]; then
            if board_set "$iid" "$shipped"; then echo "board: #$num $in_review -> $shipped (PR merged)" >&2
            else echo x >> "$fails"; fi
          fi ;;
      esac
    done

  # Open retro issues missing from the board (a scheduled retro cannot add them).
  gh issue list --state open --label "$retro" --json number -q '.[].number' 2>/dev/null \
    | while read -r num; do
        printf '%s' "$items" | python3 -c '
import json, sys
n, repo = int(sys.argv[1]), sys.argv[2]
for it in json.load(sys.stdin).get("items", []):
    c = it.get("content") or {}
    if c.get("number") == n and ("/" + repo + "/issues/") in (c.get("url") or ""):
        raise SystemExit(1)
' "$num" "$repo" || continue
        if board_item "$num" >/dev/null; then echo "board: #$num added (open retro issue)" >&2
        else echo x >> "$fails"; fi
      done

  n="$(grep -c . "$fails")"; rm -f "$fails"
  if [ "$n" -gt 0 ]; then
    echo "board: $n change(s) could not be applied; the board is still behind — run /proof-plan again" >&2
    return 1
  fi
  return 0
}
