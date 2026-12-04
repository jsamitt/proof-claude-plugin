#!/usr/bin/env bash
# scripts/board.sh against a fake `gh`: the cloud message, and what
# board_reconcile changes. Nothing here talks to GitHub.
#
#   bash tests/board-reconcile.test.sh
#
# Must run on macOS's stock bash 3.2.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
ok()  { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL  $1"; }

TMP="$(mktemp -d)"; trap 'rm -r "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/proj/.claude"
cat > "$TMP/proj/.claude/harness.json" <<'JSON'
{ "board": { "enabled": true, "name": "Board", "field": "Status",
  "stages": { "backlog": "Backlog", "in_review": "In Review", "shipped": "Shipped" } } }
JSON

# The fake gh: answers by subcommand, logs every write to $LOG.
cat > "$TMP/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$FAKE_MODE" in
  cloud) echo "HTTP 403: GitHub GraphQL is not available from Claude Code sessions" >&2; exit 1 ;;
  scope) case "$1 $2" in "project list") echo "error: your token is missing the read:project scope" >&2; exit 1 ;; esac ;;
  writefail) case "$1 $2" in "project item-archive"|"project item-edit") exit 1 ;; esac ;;
esac
case "$1 $2" in
  "repo view")
    case "$*" in *nameWithOwner*) echo "acme/app" ;; *) echo "acme" ;; esac ;;
  "project list")
    echo '{"projects":[{"number":3,"id":"PVT_1","title":"Board"}]}' ;;
  "project item-list")
    cat <<'J'
{"items":[
 {"id":"I1","status":"In Review","content":{"type":"Issue","number":1,"url":"https://github.com/acme/app/issues/1"}},
 {"id":"I2","status":"Backlog","content":{"type":"Issue","number":2,"url":"https://github.com/acme/app/issues/2"}},
 {"id":"I3","status":"In Review","content":{"type":"Issue","number":3,"url":"https://github.com/acme/app/issues/3"}},
 {"id":"I4","status":"In Review","content":{"type":"Issue","number":4,"url":"https://github.com/acme/app/issues/4"}},
 {"id":"I5","status":"Backlog","content":{"type":"Issue","number":5,"url":"https://github.com/other/repo/issues/5"}},
 {"id":"I7","status":"Shipped","content":{"type":"Issue","number":7,"url":"https://github.com/acme/app/issues/7"}},
 {"id":"I8","status":"Shipped","content":{"type":"Issue","number":8,"url":"https://github.com/acme/app/issues/8"}},
 {"id":"I9","status":"Shipped","content":{"type":"Issue","number":9,"url":"https://github.com/acme/app/issues/9"}},
 {"id":"I10","status":"In Review","content":{"type":"Issue","number":10,"url":"https://github.com/acme/app/issues/10"}},
 {"id":"O6","status":"Backlog","content":{"type":"Issue","number":6,"url":"https://github.com/other/repo/issues/6"}}
]}
J
    ;;
  "issue list")
    case "$*" in
      *closed*proof-retro*) printf '8\n' ;;
      *closed*) printf '1 COMPLETED\n2 NOT_PLANNED\n3 NOT_PLANNED\n5 NOT_PLANNED\n7 DUPLICATE\n8 COMPLETED\n9 COMPLETED\n10 \n' ;;
      *proof-retro*) printf '6\n' ;;
    esac ;;
  "issue view") echo "https://github.com/acme/app/issues/$3" ;;
  "project field-list")
    echo '{"fields":[{"id":"F1","name":"Status","options":[{"id":"O1","name":"Backlog"},{"id":"O2","name":"In Review"},{"id":"O3","name":"Shipped"}]}]}' ;;
  "project item-edit")    echo "edit $*" >> "$LOG" ;;
  "project item-archive") echo "archive $*" >> "$LOG" ;;
  "project item-add")     echo "add $*" >> "$LOG"; echo "I6" ;;
esac
GH
chmod +x "$TMP/bin/gh"
export LOG="$TMP/log"; : > "$LOG"

run() { (cd "$TMP/proj" && PATH="$TMP/bin:$PATH" bash -c '. "$1"; '"$1" _ "$ROOT/scripts/board.sh") 2>&1; }

# --- cloud: one clear line, not "not authenticated"
out="$(export FAKE_MODE=cloud; run 'board_init')"
case "$out" in *"can't be reached from a Claude cloud session"*) ok ;; *) bad "cloud message missing: $out" ;; esac
case "$out" in *"not authenticated"*|*"no project titled"*) bad "cloud run got a misleading message: $out" ;; *) ok ;; esac

# --- reconcile
out="$(run 'board_init && board_reconcile')"
grep -q 'edit .*--id I1 .*--single-select-option-id O3' "$LOG" && ok || bad "#1 (closed, completed, In Review) not moved to Shipped"
grep -q 'archive .*--id I2' "$LOG" && ok || bad "#2 (closed not planned) not archived"
grep -q 'archive .*--id I3' "$LOG" && ok || bad "#3 (not planned, In Review) not archived"
grep -q 'edit .*--id I3' "$LOG" && bad "#3 (not planned) was moved to Shipped as if built" || ok
grep -q 'archive .*--id I7' "$LOG" && ok || bad "#7 (duplicate, sitting in Shipped) not archived"
grep -q -- '--id I4' "$LOG" && bad "#4 (open) was touched" || ok
grep -q -- '--id I5' "$LOG" && bad "#5 (another repository) was touched" || ok
grep -q 'archive .*--id I8' "$LOG" && ok || bad "#8 (closed retro) not archived"
grep -q -- '--id I9' "$LOG" && bad "#9 (shipped, completed) was touched" || ok
grep -q 'add .*issues/6' "$LOG" && ok || bad "#6 (open retro, missing) not added"
case "$out" in *"#2 off the board"*"#3 off the board"*) ok ;; *) bad "changes not reported: $out" ;; esac

grep -q 'edit .*--id I10 .*O3' "$LOG" && ok || bad "#10 (closed with no recorded reason, In Review) not moved to Shipped"
grep -q -- '--id O6' "$LOG" && bad "another repository's #6 was touched" || ok
case "$out" in *"undo: gh project item-archive"*"--undo --id I2"*) ok ;; *) bad "archive report has no undo command: $out" ;; esac

# --- a project list that fails for another reason is an error, never a project number
out="$(export FAKE_MODE=scope; run 'board_init; echo "rc=$? num=[$PROOF_PROJECT_NUMBER]"')"
case "$out" in *"rc=1"*"num=[]"*) ok ;; *) bad "failed project list carried on: $out" ;; esac

# --- writes that fail make reconcile fail and say so
: > "$LOG"
out="$(export FAKE_MODE=writefail; run 'board_init && board_reconcile; echo "rc=$?"')"
case "$out" in *"could not be applied"*"rc=1"*) ok ;; *) bad "failed writes reported success: $out" ;; esac

# --- a board field named something other than Status
sed -i.bak 's/"field": "Status"/"field": "Stage"/' "$TMP/proj/.claude/harness.json"
sed -i.bak 's/"status":/"stage":/g; s/"name":"Status"/"name":"Stage"/' "$TMP/bin/gh"
: > "$LOG"; out="$(run 'board_init && board_reconcile')"
grep -q 'edit .*--id I1 ' "$LOG" && ok || bad "with board.field Stage, #1 not moved to Shipped: $out"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
