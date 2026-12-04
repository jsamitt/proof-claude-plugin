#!/usr/bin/env bash
# ============================================================================
# PreCompact — archive the transcript before it is summarised.
#
# Compaction is lossy, and the things it loses first (a decision and its
# reasoning, an unresolved bug, a rejected approach) are exactly what the
# learnings record is for. Keep the full transcript so nothing is gone for good.
# Best-effort; never interferes.
# ============================================================================
set -uo pipefail

INPUT="$(cat)"
# One value per line, so paths with spaces stay whole.
{ IFS= read -r TRANSCRIPT; IFS= read -r CWD; } < <(printf '%s' "$INPUT" | python3 -c 'import json,sys
try:
    d=json.load(sys.stdin)
    print((d.get("transcript_path","") or "-").replace("\n", " "))
    print((d.get("cwd","") or "-").replace("\n", " "))
except Exception: print("-"); print("-")' 2>/dev/null)

[ "$TRANSCRIPT" = "-" ] || [ ! -f "$TRANSCRIPT" ] && exit 0
[ "$CWD" = "-" ] && exit 0

DEST="$CWD/.claude/archive"
mkdir -p "$DEST" 2>/dev/null || exit 0
cp "$TRANSCRIPT" "$DEST/$(date +%Y%m%d-%H%M%S)-$(basename "$TRANSCRIPT")" 2>/dev/null || true

# Keep the last 20 archives; this is a safety net, not a data store.
# Line by line, not xargs: xargs would split a path with spaces and remove the wrong file.
ls -1t "$DEST"/*.jsonl 2>/dev/null | tail -n +21 | while IFS= read -r old; do rm -f "$old"; done
true
exit 0
