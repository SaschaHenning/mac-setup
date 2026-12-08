#!/usr/bin/env bash
# compare-inventory.sh — lists what the NEW Mac is missing compared to the OLD one.
#
# USAGE:  ./compare-inventory.sh <old-inventory.txt> <new-inventory.txt>
# Sections whose content is expected to differ (system, repo-local-only, size-gb)
# are shown side by side instead of diffed.
# Exit 0 = nothing missing, 1 = gaps, 2 = unusable input.

set -uo pipefail
[ $# -eq 2 ] || { echo "usage: $0 <old> <new>" >&2; exit 2; }
OLD="$1"; NEW="$2"
for f in "$OLD" "$NEW"; do
  [ -r "$f" ] || { echo "unreadable: $f" >&2; exit 2; }
  head -1 "$f" | tr -d '\r' | grep -q '^# inventory ' || { echo "not an inventory file: $f" >&2; exit 2; }
done
extract() { tr -d '\r' < "$1" | awk -v s="## $2" '$0==s {on=1; next} /^## / {on=0} on && NF' | sort -u; }
sections="$(tr -d '\r' < "$OLD" | sed -n 's/^## //p')"
[ -n "$sections" ] || { echo "no sections in $OLD" >&2; exit 2; }
gaps=0
for s in $sections; do
  case "$s" in
    system|repo-local-only|size-gb)
      printf '\n== %s (info)\n' "$s"
      printf -- '-- old:\n'; extract "$OLD" "$s" | sed 's/^/   /'
      printf -- '-- new:\n'; extract "$NEW" "$s" | sed 's/^/   /'
      continue ;;
  esac
  old_s="$(extract "$OLD" "$s")" || { echo "read failed: $OLD" >&2; exit 2; }
  new_s="$(extract "$NEW" "$s")" || { echo "read failed: $NEW" >&2; exit 2; }
  missing="$(comm -23 <(printf '%s\n' "$old_s") <(printf '%s\n' "$new_s") | sed '/^$/d')" || { echo "compare failed: $s" >&2; exit 2; }
  if [ -n "$missing" ]; then
    gaps=1
    printf '\n== %s: missing on new Mac (%s)\n' "$s" "$(printf '%s\n' "$missing" | wc -l | tr -d ' ')"
    printf '%s\n' "$missing" | sed 's/^/   /'
  fi
done
[ "$gaps" = 0 ] && printf '\nNothing missing.\n'
exit "$gaps"
