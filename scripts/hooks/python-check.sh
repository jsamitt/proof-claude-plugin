#!/usr/bin/env bash
# ============================================================================
# SessionStart — says once when python3 is missing or broken.
#
# The guards still refuse destructive commands and protected files without
# python3 (backup mode), but they can refuse a little more than usual and the
# branch-moved check is off. Silent when python3 works.
#
# Must run on macOS's stock bash 3.2. No python3 here, by definition.
# ============================================================================
cat > /dev/null   # the hook input is not needed

if command -v python3 >/dev/null 2>&1 && python3 -c 'pass' >/dev/null 2>&1; then
  exit 0
fi

msg="Proof: python3 is missing or not working, so the safety guards are in backup mode. They still refuse destructive commands and edits to protected files, but may refuse a little more than usual, and the check that stops commits after another session moved the branch is off. Install python3 to restore the full checks."
printf '{"systemMessage":"%s","hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' "$msg" "$msg"
exit 0
