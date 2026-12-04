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

# Decisions are written with printf, not python3: a refusal must still reach
# Claude Code on a machine where python3 is missing or broken.
_json_str() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' | tr '\n\t\r' '   '; }
deny() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' \
    "$(_json_str "$1")"
  exit 0
}

BUILTIN='**/.env **/.env.* **/*.pem **/*.key **/*.p12 **/*.keystore **/id_rsa **/credentials.json **/package-lock.json **/yarn.lock **/pnpm-lock.yaml **/bun.lockb'

# One line each, so a path with spaces stays whole.
if PARSED="$(printf '%s' "$INPUT" | python3 -c 'import json,sys
d = json.load(sys.stdin)
print(d.get("tool_input", {}).get("file_path", "") or "-")
print(d.get("cwd", "") or "-")' 2>/dev/null)"; then
  MODE=full
  FILE="$(printf '%s\n' "$PARSED" | sed -n 1p)"
  CWD="$(printf '%s\n' "$PARSED" | sed -n 2p)"
else
  MODE=backup
fi

# ---- backup mode: python3 is missing or broken --------------------------------
# Reads the raw JSON with sed and matches with shell globs, which treat * and **
# alike and let * cross a /, as Python's fnmatch does. It refuses too much,
# never too little: input it cannot read is refused.
json_get() {  # json_get <key> <one-line json>: a top-level or nested string value
  local v bs q
  v="$(printf '%s' "$2" | sed -nE 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)".*/\1/p')"
  bs='\'; q='"'
  v="${v//"$bs$q"/$q}"; v="${v//"$bs/"//}"; v="${v//"$bs$bs"/$bs}"
  printf '%s' "$v"
}
if [ "$MODE" = backup ]; then
  ONE="$(printf '%s' "$INPUT" | tr '\n\r' '  ')"
  FILE="$(json_get file_path "$ONE")"
  CWD="$(json_get cwd "$ONE")"
  if [ -z "$FILE" ]; then
    case "$ONE" in
      *'"file_path"'*) deny "Refused: python3 is missing, and Proof's write guard could not read this edit's file path in backup mode. Install python3 to restore the full check." ;;
    esac
    exit 0
  fi
  base="${FILE##*/}"
  case "$base" in *.example|*.sample|*.template|*.dist) exit 0 ;; esac

  EXTRA=""
  if [ -n "$CWD" ] && [ -f "$CWD/.claude/harness.json" ]; then
    cfg="$(tr '\n\r\t' '   ' < "$CWD/.claude/harness.json")"
    case "$cfg" in
      *'"protected_paths"'*)
        arr="$(printf '%s' "$cfg" | sed -nE 's/.*"protected_paths"[[:space:]]*:[[:space:]]*\[((("([^"\\]|\\.)*")|[[:space:],])*)\].*/\1/p')"
        if [ -z "$arr" ] && ! printf '%s' "$cfg" | grep -Eq '"protected_paths"[[:space:]]*:[[:space:]]*(\[[[:space:]]*\]|null)'; then
          deny "Refused: python3 is missing, and Proof's write guard could not read protected_paths in .claude/harness.json in backup mode. Install python3 to restore the full check."
        fi
        EXTRA="$(printf '%s' "$arr" | grep -oE '"([^"\\]|\\.)*"' | sed -e 's/^"//' -e 's/"$//')"
        ;;
    esac
  fi

  MATCH=""
  set -f   # the patterns are globs for case, not for the filesystem
  for pat in $BUILTIN $(printf '%s\n' "$EXTRA" | tr ' ' '\001'); do
    pat="$(printf '%s' "$pat" | tr '\001' ' ')"
    [ -n "$pat" ] || continue
    tail="${pat#\*\*/}"
    case "$FILE" in $pat) MATCH="$pat"; break ;; esac
    case "$base" in $tail) MATCH="$pat"; break ;; esac
    case "$FILE" in */$tail) MATCH="$pat"; break ;; esac
  done
  set +f
fi

# ---- full mode ---------------------------------------------------------------
if [ "$MODE" = full ]; then
[ "$FILE" = "-" ] && exit 0
CFG="$CWD/.claude/harness.json"

MATCH="$(python3 - "$FILE" "$CFG" <<'PY2' 2>/dev/null
import fnmatch, json, os, sys
path, cfg = sys.argv[1], sys.argv[2]
patterns = ["**/.env", "**/.env.*", "**/*.pem", "**/*.key", "**/*.p12", "**/*.keystore",
            "**/id_rsa", "**/credentials.json",
            "**/package-lock.json", "**/yarn.lock", "**/pnpm-lock.yaml", "**/bun.lockb"]
try:
    extra = json.load(open(cfg)).get("protected_paths") or []
    patterns += [p for p in extra if isinstance(p, str)]
except Exception:
    pass
base = os.path.basename(path)

# Templates carry no secrets and are edited legitimately when config keys change.
if any(base.endswith(sfx) for sfx in (".example", ".sample", ".template", ".dist")):
    raise SystemExit

for pat in patterns:
    tail = pat[3:] if pat.startswith("**/") else pat
    if fnmatch.fnmatch(path, pat) or fnmatch.fnmatch(base, tail) or fnmatch.fnmatch(path, "*/" + tail):
        print(pat); break
PY2
)"
fi

if [ -n "$MATCH" ]; then
  deny "Refused: '$FILE' is protected (matches '$MATCH'). Secrets, lockfiles and project-listed paths are edited by the user, not the agent. Change it by hand, or adjust protected_paths in .claude/harness.json."
fi

exit 0
