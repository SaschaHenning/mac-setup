#!/usr/bin/env bash
# compare-inventory.sh — lists what the NEW Mac is missing compared to the OLD one.
#
# USAGE:  ./compare-inventory.sh <old-inventory.txt> <new-inventory.txt>
# Sections whose content is expected to differ (system, repo-local-only, size-gb)
# are shown side by side instead of diffed. Exit 0 = nothing missing, 1 = gaps.

set -uo pipefail
[ $# -eq 2 ] || { echo "usage: $0 <old> <new>" >&2; exit 2; }
OLD="$1"; NEW="$2"
extract() { awk -v s="## $2" '$0==s {on=1; next} /^## / {on=0} on && NF' "$1" | sort -u; }
sections="$(grep '^## ' "$OLD" | sed 's/^## //')"
gaps=0
for s in $sections; do
  case "$s" in
    system|repo-local-only|size-gb)
      printf '\n== %s (info)\n' "$s"
      printf -- '-- old:\n'; extract "$OLD" "$s" | sed 's/^/   /'
      printf -- '-- new:\n'; extract "$NEW" "$s" | sed 's/^/   /'
      continue ;;
  esac
  missing="$(comm -23 <(extract "$OLD" "$s") <(extract "$NEW" "$s"))"
  if [ -n "$missing" ]; then
    gaps=1
    printf '\n== %s: missing on new Mac (%s)\n' "$s" "$(printf '%s\n' "$missing" | wc -l | tr -d ' ')"
    printf '%s\n' "$missing" | sed 's/^/   /'
  fi
done
[ "$gaps" = 0 ] && printf '\nNothing missing.\n'
exit "$gaps"
