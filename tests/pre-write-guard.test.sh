#!/usr/bin/env bash
# Regression cases for scripts/hooks/pre-write-guard.sh.
#
#   bash tests/pre-write-guard.test.sh
#
# Each case is: expected result (DENY / PASS), a tab, then a path relative to a
# throwaway project whose .claude/harness.json lists extra protected_paths.
# Every case runs twice: with python3, and with python3 hidden from the PATH
# (backup mode). Nothing is written to the paths; they are only passed as text.
# Must run on macOS's stock bash 3.2.

GUARD="$(cd "$(dirname "$0")/.." && pwd)/scripts/hooks/pre-write-guard.sh"
pass=0; fail=0

TMP="$(mktemp -d)"; trap 'rm -r "$TMP"' EXIT
PROJ="$TMP/my project"
mkdir -p "$PROJ/.claude" "$TMP/nopy"
cat > "$PROJ/.claude/harness.json" <<'JSON'
{
  "project": { "name": "Example" },
  "protected_paths": [
    "**/secrets/*",
    "config/prod.yml",
    "**/my notes.md"
  ]
}
JSON

# A PATH with the tools the guard needs, and no python3.
for t in bash cat grep sed tr awk; do
  p="$(command -v "$t")" && ln -s "$p" "$TMP/nopy/$t"
done

for mode in full backup; do
  while IFS=$'\t' read -r want rel; do
    case "$want" in ''|\#*) continue ;; esac
    json="$(python3 -c 'import json,sys; print(json.dumps({"cwd":sys.argv[1],"tool_input":{"file_path":sys.argv[1]+"/"+sys.argv[2],"content":"x"}}))' "$PROJ" "$rel")"
    if [ "$mode" = full ]; then
      out="$(printf '%s' "$json" | bash "$GUARD")"
    else
      out="$(printf '%s' "$json" | PATH="$TMP/nopy" bash "$GUARD")"
    fi
    got=PASS
    case "$out" in *'"deny"'*) got=DENY ;; esac
    if [ "$got" = "$want" ]; then
      pass=$((pass+1))
    else
      fail=$((fail+1)); printf 'FAIL  %-6s want=%-4s got=%-4s  %s\n' "$mode" "$want" "$got" "$rel"
    fi
  done <<'CASES'
# --- built-in: secrets and lockfiles
DENY	.env
DENY	web/.env.local
DENY	certs/server.pem
DENY	deploy.key
DENY	package-lock.json
DENY	mobile/yarn.lock
DENY	credentials.json
# --- the project's protected_paths
DENY	secrets/api.txt
DENY	config/prod.yml
DENY	docs/my notes.md
# --- templates and everyday files
PASS	.env.example
PASS	web/.env.local.sample
PASS	src/app.js
PASS	README.md
PASS	config/dev.yml
PASS	docs/notes.md
CASES
done

# Backup mode: a protected_paths it cannot read is refused, not ignored.
printf '{ "protected_paths": "oops" }' > "$PROJ/.claude/harness.json"
json="$(python3 -c 'import json,sys; print(json.dumps({"cwd":sys.argv[1],"tool_input":{"file_path":sys.argv[1]+"/src/app.js"}}))' "$PROJ")"
case "$(printf '%s' "$json" | PATH="$TMP/nopy" bash "$GUARD")" in
  *'"deny"'*) pass=$((pass+1)) ;;
  *) fail=$((fail+1)); echo "FAIL  backup unreadable protected_paths was not refused" ;;
esac

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
