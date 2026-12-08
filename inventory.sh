#!/usr/bin/env bash
# inventory.sh — read-only snapshot of what a Mac has installed and holds.
# Run it on the old and the new Mac, then diff with compare-inventory.sh.
#
# USAGE:  ./inventory.sh [--sizes] [OUTFILE]
#   --sizes  also measure the folders in INVENTORY_PATHS (slow: du over big trees)
#   OUTFILE  default: ./inventory-<hostname>-<date>.txt
# ENV:    CODE_DIR (default ~/Code), INVENTORY_PATHS (space-separated, ~ allowed)
# Writes only OUTFILE. Prints no secret values: SSH keys and GPG keys by name/ID only.

set -uo pipefail
SIZES=0
if [ "${1:-}" = "--sizes" ]; then SIZES=1; shift; fi
HOST="$(scutil --get LocalHostName 2>/dev/null || hostname -s)"
OUT="${1:-./inventory-$HOST-$(date +%Y%m%d-%H%M).txt}"
CODE_DIR="${CODE_DIR:-$HOME/Code}"
INVENTORY_PATHS="${INVENTORY_PATHS:-~/Code ~/Obsidian ~/.ssh ~/.gnupg ~/.claude ~/.codex ~/.config ~/Library/Application\ Support/Microsoft\ Edge ~/Library/Application\ Support/Google/Chrome}"
have() { command -v "$1" >/dev/null 2>&1; }
section() { printf '\n## %s\n' "$1"; }

{
  printf '# inventory %s %s\n' "$HOST" "$(date '+%Y-%m-%d %H:%M')"
  section "system";      printf 'macos %s\narch %s\n' "$(sw_vers -productVersion)" "$(uname -m)"
  section "brew-formula"; have brew && brew leaves 2>/dev/null | sort
  section "brew-cask";    have brew && brew list --cask 2>/dev/null | sort
  section "brew-tap";     have brew && brew tap 2>/dev/null | sort
  section "brew-service"; have brew && brew services list 2>/dev/null | awk 'NR>1 && $2=="started" {print $1}' | sort
  section "mas";          have mas && mas list 2>/dev/null | sed -E 's/^ *([0-9]+) +(.*) +\(.*$/\1 \2/; s/ +$//' | sort
  section "vscode";       have code && code --list-extensions 2>/dev/null | tr 'A-Z' 'a-z' | sort
  section "npm-global";   have npm && npm ls -g --depth=0 --parseable 2>/dev/null | sed 1d | sed -E 's#.*/node_modules/##' | sort
  section "app";          for a in /Applications/*.app "$HOME"/Applications/*.app; do [ -e "$a" ] && basename "$a" .app; done | sort -u
  section "login-item";   osascript -e 'tell application "System Events" to get the name of every login item' 2>/dev/null | tr ',' '\n' | sed 's/^ *//' | sort
  section "launch-agent"; ls "$HOME/Library/LaunchAgents" 2>/dev/null | sort
  section "ssh-key";      for k in "$HOME"/.ssh/*; do case "${k##*/}" in known_hosts*|config|authorized_keys|'*') ;; *) [ -f "$k" ] && basename "$k";; esac; done | sort
  section "gpg-secret-key"; have gpg && gpg --list-secret-keys --with-colons 2>/dev/null | awk -F: '$1=="sec" {print $5}' | sort
  section "repo"
  if [ -d "$CODE_DIR" ]; then
    for d in "$CODE_DIR"/*/; do
      d="${d%/}"; [ -e "$d/.git" ] || continue
      r="$(git -C "$d" remote get-url origin 2>/dev/null | sed -E 's#^(https://github.com/|git@github.com:)##; s#\.git$##')"
      printf '%s %s\n' "$(basename "$d")" "${r:--}"
    done
  fi
  section "repo-local-only"
  if [ -d "$CODE_DIR" ]; then
    for d in "$CODE_DIR"/*/; do
      d="${d%/}"; [ -e "$d/.git" ] || continue
      n="$(git -C "$d" log --branches --not --remotes --oneline 2>/dev/null | wc -l | tr -d ' ')"
      w="$(git -C "$d" status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
      [ "$n$w" = "00" ] || printf '%s unpushed=%s dirty=%s\n' "$(basename "$d")" "$n" "$w"
    done
  fi
  section "folder-no-git"
  [ -d "$CODE_DIR" ] && for d in "$CODE_DIR"/*/; do d="${d%/}"; [ -e "$d/.git" ] || basename "$d"; done
  if [ "$SIZES" = 1 ]; then
    section "size-gb"
    eval "set -- $INVENTORY_PATHS"
    for p in "$@"; do [ -e "$p" ] && printf '%s %s\n' "$(du -sg "$p" 2>/dev/null | cut -f1)" "$p"; done
  fi
} > "$OUT"
echo "$OUT"
