#!/usr/bin/env bash
# pacgrab installer - no git required.
#
#   curl -fsSL https://raw.githubusercontent.com/Jabir7006/pacgrab-enhanced/main/install.sh | bash  # nosemgrep
#
# What it does:
#   1. downloads pacgrab, pacgrab-tui.sh and the contrib hooks into the code
#      dir (default ~/.local/share/pacgrab-code)
#   2. symlinks pacgrab + pacgrab-tui.sh into ~/.local/bin so they are on PATH
#   3. runs `pacgrab setup`: seeds the local repo db in the state dir (default
#      ~/.local/share/pacgrab) and writes the [pacgrab] section in
#      /etc/pacman.conf (idempotent; asks for sudo once)
#   4. installs the upgrade/removal hooks (pacman wrapper + fish yay/paru hook)
#      so packages refresh on sudo pacman -Syu / yay -Syu and clean up on remove
#
# Code and state are separate: moving the code checkout never breaks the
# pacman repo Server path or the hooks.
#
# Env overrides:
#   PREFIX        where to symlink the scripts  (default: ~/.local/bin)
#   PACGRAB_CODE  pacgrab code checkout dir     (default: ~/.local/share/pacgrab-code)
#   PACGRAB_BASE  pacgrab state/repo dir        (default: ~/.local/share/pacgrab)
#   AUR_LOCAL     legacy name for PACGRAB_BASE
set -euo pipefail

REPO="Jabir7006/pacgrab-enhanced"
BRANCH="main"
RAW="https://raw.githubusercontent.com/$REPO/$BRANCH"
PREFIX="${PREFIX:-$HOME/.local/bin}"
CODE="${PACGRAB_CODE:-${XDG_DATA_HOME:-$HOME/.local/share}/pacgrab-code}"
BASE="${PACGRAB_BASE:-${AUR_LOCAL:-${XDG_DATA_HOME:-$HOME/.local/share}/pacgrab}}"

need() { command -v "$1" >/dev/null 2>&1 || { echo "error: missing $1" >&2; exit 1; }; }
need curl

echo "installing pacgrab code -> $CODE (state: $BASE)"
mkdir -p "$CODE" "$BASE" "$PREFIX"

# download scripts + contrib hooks; -f fails on HTTP error, -L follows redirects
for f in pacgrab pacgrab-tui.sh contrib/pacman contrib/fish/conf.d/pacgrab.fish; do
  echo "  fetching $f"
  mkdir -p "$CODE/$(dirname "$f")"
  curl -fsSL "$RAW/$f" -o "$CODE/$f"
done
chmod +x "$CODE/pacgrab" "$CODE/pacgrab-tui.sh" "$CODE/contrib/pacman"

# symlink into PREFIX (idempotent) so updates to $CODE are picked up immediately
for f in pacgrab pacgrab-tui.sh; do
  ln -sf "$CODE/$f" "$PREFIX/$f"
done
echo "symlinked into $PREFIX"

# seed the state repo db + wire up /etc/pacman.conf
"$CODE/pacgrab" setup

# install the upgrade/removal hooks (pacman wrapper + fish yay/paru hook)
"$CODE/pacgrab" install-hooks || echo "note: hooks not installed - run: sudo $CODE/pacgrab install-hooks"

echo
echo "done. next steps:"
echo "  sudo pacman -Sy                     # sync so the [pacgrab] repo is known"
echo "  pacgrab https://github.com/.../vX.Y.Z/app-linux-x86_64.tar.gz"
echo "  pacgrab-tui.sh                      # interactive menu (needs gum)"
case ":$PATH:" in
  *":$PREFIX:"*) ;;
  *) echo; echo "note: $PREFIX is not on PATH - add it:"; echo "  export PATH=\"$PREFIX:\$PATH\"" ;;
esac
