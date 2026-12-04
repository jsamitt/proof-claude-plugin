#!/usr/bin/env bash
# scripts/hooks/python-check.sh: silent with python3, one warning without it.
# Must run on macOS's stock bash 3.2.
CHECK="$(cd "$(dirname "$0")/.." && pwd)/scripts/hooks/python-check.sh"
fail=0
NOPY="$(mktemp -d)"; trap 'rm -r "$NOPY"' EXIT
ln -s "$(command -v cat)" "$NOPY/cat"

out="$(echo '{}' | bash "$CHECK")"
[ -z "$out" ] || { echo "FAIL  printed something with python3 present: $out"; fail=1; }

out="$(echo '{}' | PATH="$NOPY" "$BASH" "$CHECK")"
case "$out" in
  *'"systemMessage"'*'backup mode'*) ;;
  *) echo "FAIL  no backup-mode warning without python3: $out"; fail=1 ;;
esac
printf '%s' "$out" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null \
  || { echo "FAIL  warning is not valid JSON"; fail=1; }

[ "$fail" -eq 0 ] && echo "python-check: 3 passed"
exit "$fail"
