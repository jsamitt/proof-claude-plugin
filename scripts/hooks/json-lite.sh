#!/usr/bin/env bash
# ============================================================================
# json-lite.sh — just enough JSON for the guards' backup mode (no python3).
#
#   source "$(dirname "$0")/json-lite.sh"
#   json_str "$text"                 text made safe inside a JSON string
#   json_first "$json" key [after]   first string value of key, raw (still
#                                    escaped), optionally only after the first
#                                    occurrence of key <after>
#   json_unescape "$raw"             decode \" \\ \/ \n \r \t \b \f and \u00XX
#
# Not a parser. It reads the hook input Claude Code sends, which is one JSON
# object. Callers refuse rather than allow when it cannot read something.
# Linear in the input size: sed, tr and awk only, never ${var//} (quadratic on
# macOS's bash 3.2). Must run on bash 3.2 and BSD sed.
# ============================================================================

# Byte-oriented: an invalid UTF-8 byte must not make tr or sed give up.
export LC_ALL=C

# Escape for a JSON string: backslash, quote, and every control character
# (mapped to a space; a raw one makes the whole decision unparseable).
json_str() {
  printf '%s' "$1" | tr '\000-\037\177' '                                 ' \
    | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

# json_first <json> <key> [<after-key>]
# awk's index() finds the first occurrence in one pass; bash's ${s#*pat} would
# be quadratic on a long command.
json_first() {
  printf '%s' "$1" | tr '\n\r' '  ' | awk -v k="\"$2\"" -v a="${3:+\"$3\"}" '{
      s = $0
      if (a != "") { i = index(s, a); if (!i) exit; s = substr(s, i + length(a)) }
      i = index(s, k); if (!i) exit
      print substr(s, i + length(k))
    }' \
    | sed -nE 's/^[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)".*/\1/p'
}

# Build the \u00XX decoding script once: printable ASCII to itself, control
# characters to a space. Characters special to sed's replacement are escaped.
_json_u_script() {
  local hi lo ch pat i rep
  for hi in 0 1 2 3 4 5 6 7; do
    for lo in 0 1 2 3 4 5 6 7 8 9 a b c d e f; do
      case "$lo" in
        [a-f]) pat="[$lo$(printf '%s' "$lo" | tr 'a-f' 'A-F')]" ;;
        *) pat="$lo" ;;
      esac
      i=$((16#$hi$lo))
      if [ "$i" -lt 32 ] || [ "$i" -eq 127 ]; then
        rep=' '
      else
        ch="$(printf "\\$(printf '%03o' "$i")")"
        case "$ch" in
          '\') rep='\\' ;; '/') rep='\/' ;; '&') rep='\&' ;;
          *) rep="$ch" ;;
        esac
      fi
      printf 's/\\\\u00%s%s/%s/g\n' "$hi" "$pat" "$rep"
    done
  done
}

json_unescape() {
  local soh out
  soh="$(printf '\001')"
  # An escaped backslash is parked as \001 first, so "\\u0041" stays literal.
  out="$(printf '%s' "$1" | sed -e 's/\\\\/'"$soh"'/g' -e 's/\\"/"/g' -e 's#\\/#/#g' \
      -e 's/\\[nrtbf]/ /g')"
  local dec
  case "$out" in
    *'\u'*) dec="$(printf '%s' "$out" | sed -f <(_json_u_script))" && out="$dec" ;;  # on failure keep the text undecoded
  esac
  printf '%s' "$out" | tr '\001' '\\'
}
