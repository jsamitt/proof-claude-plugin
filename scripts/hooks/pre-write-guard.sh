#!/usr/bin/env bash
# ============================================================================
# PreToolUse(Edit|Write|MultiEdit) — protected-path guardrail.
#
# Blocks edits to files that should never be rewritten by an agent: secrets,
# lockfiles, and anything the project lists in protected_paths. Reads the
# project config when present; falls back to a safe built-in list when not,
# so a repo without Proof configured is still protected.
#
# Without python3 it runs in backup mode (plain shell, same patterns) instead
# of letting everything through. Must run on macOS's stock bash 3.2.
# Regression cases: tests/pre-write-guard.test.sh
# ============================================================================
set -uo pipefail

INPUT="$(cat)"

# Refusals are written with printf, not python3: a refusal must still reach
# Claude Code on a machine where python3 is missing or broken.
HERE="${0%/*}"; [ "$HERE" = "$0" ] && HERE=.   # run by bare name from its own folder
. "$HERE/json-lite.sh" 2>/dev/null || {
  printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"Proof guard is incomplete (json-lite.sh missing). Reinstall Proof."}}'
  exit 0
}
deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' \
    "$(json_str "$1")"
  exit 0
}
refuse_match() {  # refuse_match <file> <pattern>
  deny "Refused: '$1' is protected (matches '$2'). Secrets, lockfiles and project-listed paths are edited by the user, not the agent. Change it by hand, or adjust protected_paths in .claude/harness.json."
}

# The one list of built-in patterns, used by both modes. Templates
# (.example, .sample, .template, .dist) carry no secrets and are never refused.
BUILTIN='**/.env **/.env.* **/*.pem **/*.key **/*.p12 **/*.keystore **/id_rsa **/credentials.json **/package-lock.json **/yarn.lock **/pnpm-lock.yaml **/bun.lockb'

# ---- full mode: python3 reads the input and matches -----------------------------
# Paths travel inside python only, never through a shell line split, so a path
# containing a newline or space is matched whole. Prints the matched pattern
# and the path as JSON, or nothing.
if FOUND="$(printf '%s' "$INPUT" | python3 -c '
import fnmatch, json, os, sys
d = json.load(sys.stdin)
path = d.get("tool_input", {}).get("file_path", "") or ""
cwd = d.get("cwd", "") or ""
if not path:
    raise SystemExit
patterns = sys.argv[1].split()
try:
    extra = json.load(open(os.path.join(cwd, ".claude", "harness.json"))).get("protected_paths") or []
    patterns += [p for p in extra if isinstance(p, str)]
except Exception:
    pass
base = os.path.basename(path)
if any(base.endswith(sfx) for sfx in (".example", ".sample", ".template", ".dist")):
    raise SystemExit
for pat in patterns:
    tail = pat[3:] if pat.startswith("**/") else pat
    if fnmatch.fnmatch(path, pat) or fnmatch.fnmatch(base, tail) or fnmatch.fnmatch(path, "*/" + tail):
        print(json.dumps([pat, path])); break
' "$BUILTIN" 2>/dev/null)"; then
  [ -z "$FOUND" ] && exit 0
  # Both values are JSON-escaped already; strip the array to two plain fields.
  pat="$(json_unescape "$(printf '%s' "$FOUND" | sed -nE 's/^\["(([^"\\]|\\.)*)", .*/\1/p')")"
  file="$(json_unescape "$(printf '%s' "$FOUND" | sed -nE 's/^\["([^"\\]|\\.)*", "(([^"\\]|\\.)*)"\]$/\2/p')")"
  refuse_match "$file" "$pat"
fi

# ---- backup mode: python3 is missing or broken ---------------------------------
# Reads the raw JSON with json-lite and matches with shell globs, which treat *
# and ** alike and let * cross a /, as Python's fnmatch does. It refuses too
# much, never too little: input it cannot read is refused.
FILE="$(json_unescape "$(json_first "$INPUT" file_path tool_input)")"
CWD="$(json_unescape "$(json_first "$INPUT" cwd)")"
if [ -z "$FILE" ]; then
  # A file_path we can see but not read, or a key written with \u escapes
  # (which this reader does not decode in key names), is refused.
  if printf '%s' "$INPUT" | grep -Eq '"file_path"[[:space:]]*:[[:space:]]*"[^"]|"[^"]*\\u00[0-9a-fA-F]{2}[^"]*"[[:space:]]*:'; then
    deny "Refused: python3 is missing, and Proof's write guard could not read this edit's file path in backup mode. Install python3 to restore the full check."
  fi
  exit 0
fi
base="${FILE##*/}"
case "$base" in *.example|*.sample|*.template|*.dist) exit 0 ;; esac

EXTRA=""
if [ -n "$CWD" ] && [ -f "$CWD/.claude/harness.json" ]; then
  cfg="$(tr '\n\r\t' '   ' < "$CWD/.claude/harness.json")"
  if printf '%s' "$cfg" | grep -q '"protected_paths"'; then
    arr="$(printf '%s' "$cfg" | sed -nE 's/.*"protected_paths"[[:space:]]*:[[:space:]]*\[((("([^"\\]|\\.)*")|[[:space:],])*)\].*/\1/p')"
    if [ -z "$arr" ] && ! printf '%s' "$cfg" | grep -Eq '"protected_paths"[[:space:]]*:[[:space:]]*(\[[[:space:]]*\]|null)'; then
      deny "Refused: python3 is missing, and Proof's write guard could not read protected_paths in .claude/harness.json in backup mode. Install python3 to restore the full check."
    fi
    EXTRA="$(printf '%s' "$arr" | grep -oE '"([^"\\]|\\.)*"' | sed -e 's/^"//' -e 's/"$//')"
  fi
fi

set -f   # the patterns are globs for case, not for the filesystem
nl='
'
for pat in $BUILTIN; do
  tail="${pat#\*\*/}"
  case "$FILE" in $pat|*/$tail) refuse_match "$FILE" "$pat" ;; esac
  case "$base" in $tail) refuse_match "$FILE" "$pat" ;; esac
done
# Project patterns may contain spaces: one per line.
while IFS= read -r pat; do
  [ -n "$pat" ] || continue
  pat="$(json_unescape "$pat")"
  tail="${pat#\*\*/}"
  case "$FILE" in $pat|*/$tail) refuse_match "$FILE" "$pat" ;; esac
  case "$base" in $tail) refuse_match "$FILE" "$pat" ;; esac
done <<EOF
$EXTRA
EOF
set +f

exit 0
