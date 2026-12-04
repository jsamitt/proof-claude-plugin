#!/usr/bin/env bash
# Edge cases for both guards, from the PR #47 breaker review. Raw JSON is
# written byte for byte (printf '%s'), so escapes such as   reach the
# guard exactly as a JSON producer could send them.
#
#   bash tests/guard-edge.test.sh
#
# Each case runs with python3 (full) and without it (backup) unless marked.
# Must run on macOS's stock bash 3.2.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BG="$ROOT/scripts/hooks/pre-bash-guard.sh"
WG="$ROOT/scripts/hooks/pre-write-guard.sh"
pass=0; fail=0

TMP="$(mktemp -d)"; trap 'rm -r "$TMP"' EXIT
mkdir -p "$TMP/nopy"
for t in bash cat dirname grep sed tr awk git; do
  p="$(command -v "$t")" && ln -s "$p" "$TMP/nopy/$t"
done

run() {  # run <mode> <guard> <json> -> guard stdout
  if [ "$1" = full ]; then printf '%s' "$3" | bash "$2"
  else printf '%s' "$3" | PATH="$TMP/nopy" "$BASH" "$2"; fi
}
verdict() { case "$1" in *'"deny"'*) echo DENY ;; *'"ask"'*) echo ASK ;; *) echo PASS ;; esac; }
check() {  # check <modes> <guard> <want> <label> <json>
  local m out got
  for m in $1; do
    out="$(run "$m" "$2" "$5")"; got="$(verdict "$out")"
    if [ "$got" != "$3" ]; then
      fail=$((fail+1)); printf 'FAIL  %-6s want=%-4s got=%-4s  %s\n' "$m" "$3" "$got" "$4"; continue
    fi
    # Every decision must be valid JSON, or Claude Code drops it.
    if [ -n "$out" ] && ! printf '%s' "$out" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null; then
      fail=$((fail+1)); printf 'FAIL  %-6s invalid JSON  %s\n' "$m" "$4"; continue
    fi
    pass=$((pass+1))
  done
}
B='full backup'
D='git reset'; H='--hard'     # kept apart so this file's own text never trips a live guard

# --- \u escapes: decoded, never a way past backup mode
check "$B" "$BG" DENY 'u0020 between words'   "{\"tool_input\":{\"command\":\"$D\\u0020$H\"}}"
check "$B" "$BG" DENY 'u002f as the root'     '{"tool_input":{"command":"rm -rf /"}}'
check "$B" "$BG" DENY 'upper-case hex u002F'  '{"tool_input":{"command":"rm -rf /"}}'
check "$B" "$WG" DENY 'u002e in .env'         '{"tool_input":{"file_path":"/x/.env"},"cwd":"/tmp"}'
check "$B" "$BG" PASS 'escaped backslash before u stays literal' '{"tool_input":{"command":"echo \\\\u0041"}}'

# --- the command inside tool_input wins over a later key of the same name
check "$B" "$BG" DENY 'second command key'    "{\"tool_input\":{\"description\":\"x\",\"command\":\"$D $H\"},\"command\":\"ls\"}"

# --- a newline inside a path is part of the path
check "$B" "$WG" DENY 'newline in path'       '{"tool_input":{"file_path":"/x/ok\n/.env"},"cwd":"/tmp"}'

# --- control characters in a refused path still give valid JSON
check "$B" "$WG" DENY 'escape char in path'   '{"tool_input":{"file_path":"/x/\u001b/.env"},"cwd":"/tmp"}'
check "$B" "$WG" DENY 'backspace in path'     '{"tool_input":{"file_path":"/x/\b/.env"},"cwd":"/tmp"}'
check "$B" "$WG" DENY 'form feed in path'     '{"tool_input":{"file_path":"/x/\f/.env"},"cwd":"/tmp"}'
check "$B" "$WG" DENY 'backslash in path'     '{"tool_input":{"file_path":"/x/a\\b/.env"},"cwd":"/tmp"}'

# --- round 2: input that can't be read is refused, never waved through
check backup "$WG" DENY 'escaped key name file'""'u005fpath' '{"tool_input":{"file\u005fpath":"/x/.env"},"cwd":"/tmp"}'
inv="$(printf '{"tool_input":{"command":"echo \377\376 ; %s %s"}}' "$D" "$H")"
for m in $B; do
  out="$(printf '%s' "$inv" | LC_ALL=en_US.UTF-8 PATH="$([ $m = backup ] && echo "$TMP/nopy" || echo "$PATH")" "$BASH" "$BG")"
  if [ "$(verdict "$out")" = DENY ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL  $m invalid UTF-8 byte: $(verdict "$out")"; fi
done
# --- run by bare name from the guards' own folder: still checks, no "incomplete" refusal
out="$(cd "$ROOT/scripts/hooks" && printf '%s' '{"tool_input":{"command":"ls"}}' | bash pre-bash-guard.sh)"
if [ -z "$out" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL  bare-name run: $out"; fi

# --- a long everyday command finishes well inside the 10-second hook timeout
big="$(python3 -c 'import json; print(json.dumps({"tool_input":{"command":"cat <<X > notes.txt\n" + "line with \"quotes\" and \\ backslash\n"*1500 + "X"}}))')"
for m in $B; do
  start=$(date +%s); out="$(run "$m" "$BG" "$big")"; secs=$(( $(date +%s) - start ))
  if [ "$(verdict "$out")" = PASS ] && [ "$secs" -le 3 ]; then pass=$((pass+1))
  else fail=$((fail+1)); printf 'FAIL  %-6s 55KB heredoc: %s in %ss\n' "$m" "$(verdict "$out")" "$secs"; fi
done

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
