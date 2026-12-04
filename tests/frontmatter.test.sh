#!/usr/bin/env bash
# Checks every skill's and agent's frontmatter.
#
#   bash tests/frontmatter.test.sh
#
# `claude plugin validate` checks neither of the two ways frontmatter silently breaks:
#   - a `model:` typo (`model: haikuu`) passes validation and only fails when the
#     skill runs;
#   - an unquoted description containing ": " is a YAML error, and the skill then
#     loads with empty frontmatter and is never offered.
# This test checks both. It also requires every skill to say `model: inherit` (commands
# stay on the session's model, so the prompt cache survives; see README, "Models"),
# pins each skill's and agent's `effort`, checks effort values, and requires the
# builder to say `model: inherit`, because the skill that spawns it passes the model.
#
# The fixtures at the bottom prove the checker itself: each one is a small file with
# the result it must produce. Add one whenever the parser is fooled.
# Must run on macOS's stock bash 3.2.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
pass=0; fail=0

# Prints the frontmatter block (between the opening and closing ---), CR and BOM
# stripped. Exit 1 when there is no opening --- on line 1, 2 when it never closes.
frontmatter() {
  awk '
    { sub(/\r$/, "") }
    NR == 1 { sub(/^\xef\xbb\xbf/, ""); if ($0 != "---") exit 1; open = 1; next }
    open && $0 == "---" { closed = 1; exit }
    open { print }
    END { if (!open) exit 1; if (!closed) exit 2 }
  ' "$1"
}

# The value of one key, with a trailing comment, surrounding space and matching
# quotes removed. The key counts only as YAML reads it: "key:" then a space, a tab or
# the end of the line ("model:inherit" is one bare string, not a key).
fm_value() {
  printf '%s\n' "$1" | awk -v key="$2" '
    index($0, key ":") == 1 {
      rest = substr($0, length(key) + 2)
      if (rest != "" && rest !~ /^[ \t]/) next
      v = rest
      sub(/^[ \t]+/, "", v)
      if (v ~ /^"[^"]*"[ \t]+#/ || v ~ /^\047[^\047]*\047[ \t]+#/) sub(/[ \t]+#.*$/, "", v)
      else if (v !~ /^["\047]/) sub(/[ \t]+#.*$/, "", v)
      sub(/[ \t]+$/, "", v)
      if (v ~ /^".*"$/ || v ~ /^\047.*\047$/) v = substr(v, 2, length(v) - 2)
      print v; exit
    }'
}

# How many lines set this key. YAML parsers disagree on a duplicate key (some error,
# some take the last), so the checker refuses one.
fm_count() {
  printf '%s\n' "$1" | awk -v key="$2" '
    index($0, key ":") == 1 { rest = substr($0, length(key) + 2); if (rest == "" || rest ~ /^[ \t]/) n++ }
    END { print n + 0 }'
}

fm_raw() {
  printf '%s\n' "$1" | awk -v key="$2" 'index($0, key ":") == 1 { v = substr($0, length(key) + 2); sub(/^[ \t]+/, "", v); print v; exit }'
}

# The effort each skill and agent sets. "none" means it sets no effort, so the user's
# own level holds. Unknown names fail, so a new skill or agent gets a line here.
expected_effort() {
  case "$1" in
    proof-spec|proof-plan|proof-work|proof-fix) echo high ;;
    proof-release|proof-ship) echo low ;;
    proof-review|proof-design|proof-retro|proof-handoff|proof-learn|proof-init) echo none ;;
    proof-review-breaker) echo high ;;
    proof-builder|proof-review-correctness|proof-review-risk|proof-review-design) echo none ;;
    proof-x) echo none ;;   # a stand-in agent, used only by the fixtures below
    *) echo "" ;;
  esac
}

# check_effort NAME VALUE — prints a reason, or nothing when it is right.
check_effort() {
  case "$2" in
    ''|low|medium|high|xhigh|max) ;;
    *) echo "effort: $2 is not low, medium, high, xhigh or max"; return ;;
  esac
  want="$(expected_effort "$1")"
  [ -n "$want" ] || { echo "no effort listed for $1 in this test"; return; }
  if [ "$want" = none ] && [ -n "$2" ]; then echo "effort: $2, expected no effort (the user's own setting holds)"; return; fi
  if [ "$want" != none ] && [ "$2" != "$want" ]; then echo "effort: ${2:-none}, expected effort: $want"; return; fi
}

# check_file FILE KIND NAME — KIND is skill or agent. Prints "OK" or the reason it fails.
check_file() {
  file="$1"; kind="$2"; name="$3"
  fm="$(frontmatter "$file")"; rc=$?
  [ $rc -eq 1 ] && { echo "no frontmatter"; return; }
  [ $rc -eq 2 ] && { echo "frontmatter never closes"; return; }

  for k in name description model effort; do
    [ "$(fm_count "$fm" "$k")" -le 1 ] || { echo "$k is set twice (YAML parsers disagree on which wins)"; return; }
  done
  [ -n "$(fm_value "$fm" name)" ] || { echo "no name"; return; }
  desc="$(fm_raw "$fm" description)"
  [ -n "$desc" ] || { echo "no description"; return; }
  tab="$(printf '\t')"
  case "$desc" in
    \"*|\'*|'|'*|'>'*) ;;
    *': '*|*":$tab"*|*:) echo "unquoted description contains ':' before a space or at the end (YAML error)"; return ;;
    '*'*|'&'*|'!'*|'['*|'{'*|'@'*|'`'*|'%'*) echo "unquoted description starts with a YAML indicator (YAML error)"; return ;;
  esac

  model="$(fm_value "$fm" model)"
  if [ "$kind" = skill ]; then
    case "$model" in
      inherit) ;;
      '') echo "no model"; return ;;
      *) echo "model: $model, expected inherit (commands stay on the session's model)"; return ;;
    esac
  else
    case "$model" in
      ''|opus|sonnet|haiku|fable|inherit) ;;
      *) echo "model: $model is not opus, sonnet, haiku, fable or inherit"; return ;;
    esac
    if [ "$name" = proof-builder ] && [ "$model" != inherit ]; then
      echo "proof-builder must be model: inherit"; return
    fi
    case "$name" in
      proof-review-*) [ "$model" = sonnet ] || { echo "$name must be model: sonnet (models.review overrides it per project)"; return; } ;;
    esac
  fi
  why="$(check_effort "$name" "$(fm_value "$fm" effort)")"
  [ -n "$why" ] && { echo "$why"; return; }
  echo OK
}

expect() {  # expect WANT FILE KIND NAME LABEL — WANT is exactly OK, or a substring of the reason
  got="$(check_file "$2" "$3" "$4")"
  if [ "$1" = OK ]; then
    [ "$got" = OK ] && ok=1 || ok=0
  else
    case "$got" in OK) ok=0 ;; *"$1"*) ok=1 ;; *) ok=0 ;; esac
  fi
  if [ $ok -eq 1 ]; then
    pass=$((pass+1))
  else
    fail=$((fail+1)); printf 'FAIL  %s: want "%s", got "%s"\n' "$5" "$1" "$got"
  fi
}

# --- the real files
for f in "$ROOT"/skills/*/SKILL.md; do
  n="$(basename "$(dirname "$f")")"
  expect OK "$f" skill "$n" "${f#$ROOT/}"
done
for f in "$ROOT"/agents/*.md; do
  n="$(basename "$f" .md)"
  expect OK "$f" agent "$n" "${f#$ROOT/}"
done
[ -f "$ROOT/agents/proof-builder.md" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  agents/proof-builder.md is missing"; }
for n in proof-spec proof-plan proof-work proof-fix proof-review proof-design proof-retro proof-handoff proof-learn proof-init proof-release proof-ship; do
  [ -f "$ROOT/skills/$n/SKILL.md" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL  skills/$n/SKILL.md is missing (it has a tier in this test)"; }
done
# The /proof-ship alias starts only when the user types it.
grep -q '^disable-model-invocation: true$' "$ROOT/skills/proof-ship/SKILL.md" && pass=$((pass+1)) \
  || { fail=$((fail+1)); echo "FAIL  skills/proof-ship/SKILL.md must set disable-model-invocation: true"; }

# --- fixtures: the checker must catch these, and must not trip on these
fx() {  # fx WANT KIND NAME LABEL — file body on stdin
  f="$TMP/fx.md"; cat > "$f"; expect "$1" "$f" "$2" "$3" "fixture: $4"
}
fx OK skill proof-spec "plain" <<'X'
---
name: proof-spec
description: Use when turning an idea into something buildable
model: inherit
effort: high
---
X
printf -- '---\r\nname: proof-spec\r\ndescription: Builds things\r\nmodel: inherit\r\neffort: high\r\n---\r\n' > "$TMP/crlf.md"
expect OK "$TMP/crlf.md" skill proof-spec "fixture: CRLF line endings"
printf '\357\273\277---\nname: proof-spec\ndescription: Builds things\nmodel: inherit\neffort: high\n---\n' > "$TMP/bom.md"
expect OK "$TMP/bom.md" skill proof-spec "fixture: byte-order mark"
fx OK skill proof-spec "quoted model" <<'X'
---
name: proof-spec
description: Builds things
model: "inherit"
effort: "high"
---
X
fx OK skill proof-spec "trailing space and comment" <<'X'
---
name: proof-spec
description: Builds things
model: inherit   # session model
effort: high   # judgement
---
X
fx OK skill proof-learn "quoted description with ': '" <<'X'
---
name: proof-learn
description: "Owns what the project knows: records a lesson"
model: inherit
---
X
fx "expected inherit" skill proof-release "typo" <<'X'
---
name: proof-release
description: Ships things
model: haikuu
---
X
fx "expected inherit" skill proof-spec "a skill pinned to a model" <<'X'
---
name: proof-spec
description: Builds things
model: opus
effort: high
---
X
fx "expected effort: high" skill proof-spec "judgement skill without its effort" <<'X'
---
name: proof-spec
description: Builds things
model: inherit
---
X
fx "expected effort: low" skill proof-release "release at the wrong effort" <<'X'
---
name: proof-release
description: Releases things
model: inherit
effort: high
---
X
fx "expected no effort" skill proof-learn "effort where the user's setting should hold" <<'X'
---
name: proof-learn
description: Records lessons
model: inherit
effort: medium
---
X
fx "is not low, medium" skill proof-spec "effort typo" <<'X'
---
name: proof-spec
description: Builds things
model: inherit
effort: hgh
---
X
fx "no effort listed" skill proof-new "a new skill not in this test" <<'X'
---
name: proof-new
description: Does a new thing
model: inherit
---
X
fx "no model" skill proof-spec "missing model" <<'X'
---
name: proof-spec
description: Builds things
---
X
fx "never closes" skill proof-spec "unterminated, model in the body" <<'X'
---
name: proof-spec
description: Builds things

model: opus
X
fx "YAML error" skill proof-spec "unquoted ': ' in description" <<'X'
---
name: proof-spec
description: Owns what the project knows: records a lesson
model: opus
---
X
fx "expected inherit" skill proof-spec "model: OK must not pass" <<'X'
---
name: proof-spec
description: Builds things
model: OK
---
X
fx "YAML error" skill proof-spec "description ending in ':'" <<'X'
---
name: proof-spec
description: Use when X:
model: opus
---
X
fx "YAML indicator" skill proof-spec "description starting with '*'" <<'X'
---
name: proof-spec
description: *bad
model: opus
---
X
fx "no frontmatter" agent proof-review-risk "blank first line" <<'X'

---
name: proof-review-risk
description: Reviews risk
model: sonnet
---
X
printf -- '---\r\nname: proof-x\r\ndescription: Reviews\r\nmodel: bogus\r\n---\r\n' > "$TMP/agent-crlf.md"
expect "is not opus" "$TMP/agent-crlf.md" agent proof-x "fixture: agent, CRLF, bad model"
fx "no model" skill proof-learn "no space after the colon is not a key" <<'X'
---
name: proof-learn
description: Records lessons
model:inherit
---
X
fx "expected effort: high" skill proof-spec "effort with no space is not set" <<'X'
---
name: proof-spec
description: Builds things
model: inherit
effort:high
---
X
fx "effort is set twice" skill proof-spec "duplicate effort" <<'X'
---
name: proof-spec
description: Builds things
model: inherit
effort: high
effort: low
---
X
fx OK skill proof-spec "comment after a quoted value" <<'X'
---
name: proof-spec
description: Builds things
model: "inherit" # session
effort: "high" # judgement
---
X
fx OK agent proof-x "agent on fable" <<'X'
---
name: proof-x
description: Reviews
model: fable
---
X
fx "must be model: sonnet" agent proof-review-risk "reviewer pinned to opus" <<'X'
---
name: proof-review-risk
description: Reviews
model: opus
---
X
fx "is not opus" agent proof-review-risk "agent model typo" <<'X'
---
name: proof-review-risk
description: Reviews
model: fabel
---
X
fx "expected effort: high" agent proof-review-breaker "breaker without its effort" <<'X'
---
name: proof-review-breaker
description: Breaks things
model: sonnet
---
X
fx "is not low, medium" agent proof-review-breaker "agent effort typo" <<'X'
---
name: proof-review-breaker
description: Breaks things
model: sonnet
effort: maximum
---
X
fx "must be model: inherit" agent proof-builder "builder pinned" <<'X'
---
name: proof-builder
description: Builds the plan
model: sonnet
---
X

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
