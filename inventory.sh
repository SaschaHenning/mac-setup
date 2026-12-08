#!/usr/bin/env bash
# inventory.sh — snapshot of what a Mac has installed and holds, for an old-vs-new check.
# Run it on the old and the new Mac, then diff with compare-inventory.sh.
#
# USAGE:  ./inventory.sh [--sizes] [OUTFILE]
#   --sizes  also measure the folders in INVENTORY_PATHS (slow: du over big trees)
#   OUTFILE  default: ~/inventory-<hostname>-<date>.txt (keep it out of public repos:
#            it lists host name, private repo names, SSH key file names, GPG key IDs)
# ENV:    CODE_DIR (default ~/Code), INVENTORY_PATHS (one path per line, leading ~/ allowed)
#
# Changes nothing on the machine except OUTFILE (mode 600): git runs with
# --no-optional-locks, gpg only when ~/.gnupg exists (gpg may still start its agent). The login-item query asks
# System Events, which can trigger a one-time macOS Automation prompt.
# Prints no secret values: SSH keys and GPG keys by name/ID only, remote URLs
# without user, token or query.

set -uo pipefail
umask 077
SIZES=0; OUT=""
for a in "$@"; do
  case "$a" in
    --sizes) SIZES=1 ;;
    -*) echo "unknown option: $a" >&2; exit 2 ;;
    *) OUT="$a" ;;
  esac
done
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && { eval "$("$b" shellenv)"; break; }; done
HOST="$(scutil --get LocalHostName 2>/dev/null || hostname -s)"
OUT="${OUT:-$HOME/inventory-$HOST-$(date +%Y%m%d-%H%M).txt}"
CODE_DIR="${CODE_DIR:-$HOME/Code}"
DEFAULT_PATHS="$HOME/Code
$HOME/Obsidian
$HOME/.ssh
$HOME/.gnupg
$HOME/.claude
$HOME/.codex
$HOME/.config
$HOME/Library/Application Support/Microsoft Edge
$HOME/Library/Application Support/Google/Chrome"
INVENTORY_PATHS="${INVENTORY_PATHS:-$DEFAULT_PATHS}"
have() { command -v "$1" >/dev/null 2>&1; }
section() { printf '\n## %s\n' "$1"; }
repos() { for d in "$CODE_DIR"/*/; do [ -d "$d" ] && printf '%s\n' "${d%/}"; done; }
clean_url() { sed -E 's#^[a-zA-Z+]+://##; s#^[^@/]*@##; s#[?#].*$##; s#^github\.com[:/]##; s#\.git$##'; }

{
  printf '# inventory %s %s\n' "$HOST" "$(date '+%Y-%m-%d %H:%M')"
  section "system";       printf 'macos %s\narch %s\n' "$(sw_vers -productVersion)" "$(uname -m)"
  section "brew-formula"; have brew && brew leaves 2>/dev/null | sort
  section "brew-cask";    have brew && brew list --cask 2>/dev/null | sort
  section "brew-tap";     have brew && brew tap 2>/dev/null | sort
  section "brew-service"; have brew && brew services list 2>/dev/null | awk 'NR>1 && $2=="started" {print $1}' | sort
  section "mas";          have mas && mas list 2>/dev/null | sed -E 's/^ *([0-9]+) +(.*) +\(.*$/\1 \2/; s/ +$//' | sort
  section "vscode";       have code && code --list-extensions 2>/dev/null | tr 'A-Z' 'a-z' | sort
  section "npm-global";   have npm && npm ls -g --depth=0 --parseable 2>/dev/null | sed 1d | sed -E 's#.*/node_modules/##' | sort
  section "app";          for a in /Applications/*.app "$HOME"/Applications/*.app; do [ -e "$a" ] && basename "$a" .app; done | sort -u
  section "login-item"
  osascript -e 'set AppleScript'"'"'s text item delimiters to linefeed' \
    -e 'tell application "System Events" to set n to name of every login item' -e 'n as text' 2>/dev/null | sort
  section "launch-agent"; for f in "$HOME"/Library/LaunchAgents/*; do [ -e "$f" ] && basename "$f"; done | sort
  section "ssh-key";      for k in "$HOME"/.ssh/*; do case "${k##*/}" in known_hosts*|config|authorized_keys) ;; *) [ -f "$k" ] && basename "$k";; esac; done | sort
  section "gpg-secret-key"
  [ -d "$HOME/.gnupg" ] && have gpg && gpg --list-secret-keys --with-colons 2>/dev/null | awk -F: '$1=="sec" {print $5}' | sort
  section "repo"
  repos | while IFS= read -r d; do
    [ -e "$d/.git" ] || continue
    r="$(git --no-optional-locks -C "$d" remote get-url origin 2>/dev/null | clean_url)"
    printf '%s %s\n' "$(basename "$d")" "${r:--}"
  done
  section "repo-local-only"
  repos | while IFS= read -r d; do
    [ -e "$d/.git" ] || continue
    n="$(git --no-optional-locks -C "$d" log --branches --not --remotes --oneline 2>/dev/null | wc -l | tr -d ' ')"
    w="$(git --no-optional-locks -C "$d" status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
    [ "$n$w" = "00" ] || printf '%s unpushed=%s dirty=%s\n' "$(basename "$d")" "$n" "$w"
  done
  section "folder-no-git"
  repos | while IFS= read -r d; do
    case "$d" in *-worktrees) continue ;; esac
    [ -e "$d/.git" ] || basename "$d"
  done
  if [ "$SIZES" = 1 ]; then
    section "size-gb"
    printf '%s\n' "$INVENTORY_PATHS" | while IFS= read -r p; do
      [ -n "$p" ] || continue
      case "$p" in \~/*) p="$HOME/${p#\~/}" ;; esac
      [ -e "$p" ] && printf '%s %s\n' "$(du -sg "$p" 2>/dev/null | cut -f1)" "$p"
    done
  fi
  :
} > "$OUT" || { echo "cannot write $OUT" >&2; exit 1; }
echo "$OUT"
