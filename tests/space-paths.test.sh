#!/usr/bin/env bash
# Hooks keep working when the project folder has a space in its name.
#
#   bash tests/space-paths.test.sh
#
# stop-verify.sh and precompact-archive.sh once read two values with
# `read -r A B`, which split a path at its first space: the finish-line check
# was silently skipped and the transcript was never archived.
# Must run on macOS's stock bash 3.2.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
ok()  { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL  $1"; }

TMP="$(mktemp -d)"; trap 'rm -r "$TMP"' EXIT
PROJ="$TMP/my project"
mkdir -p "$PROJ/.claude"
cat > "$PROJ/.claude/harness.json" <<'JSON'
{ "commands": { "test": "exit 3" }, "verify": { "on_stop": true, "steps": ["test"] } }
JSON
j() { python3 -c 'import json,sys; print(json.dumps(dict(zip(sys.argv[1::2], sys.argv[2::2]))))' "$@"; }

# --- stop-verify: a failing step blocks the stop
out="$(j cwd "$PROJ" | bash "$ROOT/scripts/hooks/stop-verify.sh")"
case "$out" in *'"block"'*) ok ;; *) bad "stop-verify did not block in a folder with a space: [$out]" ;; esac

# --- stop-verify: still never loops once a stop hook is active
out="$(python3 -c 'import json,sys; print(json.dumps({"cwd":sys.argv[1],"stop_hook_active":True}))' "$PROJ" \
  | bash "$ROOT/scripts/hooks/stop-verify.sh")"
[ -z "$out" ] && ok || bad "stop-verify blocked while stop_hook_active: [$out]"

# --- precompact-archive: the transcript is copied into the project
mkdir -p "$TMP/transcripts dir"
printf '{}\n' > "$TMP/transcripts dir/session one.jsonl"
j transcript_path "$TMP/transcripts dir/session one.jsonl" cwd "$PROJ" | bash "$ROOT/scripts/hooks/precompact-archive.sh"
n="$(ls "$PROJ/.claude/archive" 2>/dev/null | grep -c 'session one.jsonl$')"
[ "$n" -eq 1 ] && ok || bad "precompact did not archive into a folder with a space ($n copies)"

# --- precompact-archive: pruning keeps 20 and removes only archive files
for i in $(seq -w 1 25); do printf '{}\n' > "$PROJ/.claude/archive/2020$i old.jsonl"; touch -t "2020010100$i" "$PROJ/.claude/archive/2020$i old.jsonl"; done
printf 'keep\n' > "$TMP/my"   # what `xargs rm` would have hit: the path up to its first space
j transcript_path "$TMP/transcripts dir/session one.jsonl" cwd "$PROJ" | bash "$ROOT/scripts/hooks/precompact-archive.sh"
n="$(ls "$PROJ/.claude/archive" | grep -c '\.jsonl$')"
[ "$n" -eq 20 ] && ok || bad "precompact kept $n archives, want 20"
[ -f "$TMP/my" ] && ok || bad "precompact pruning removed a file outside the archive"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
