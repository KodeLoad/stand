#!/bin/sh
#
# install.sh
# Install stand (Summon Terminal Agents, Never Disconnect), the KodeLoad
# fork of kitty, from source:
#
#   curl -fsSL https://raw.githubusercontent.com/KodeLoad/stand/master/install.sh | sh
#
# Re-running it updates an existing install. Environment variables:
#   STAND_DIR     where the source is cloned (default: ~/.local/share/stand)
#   STAND_BIN     where stand (and kitten) are linked (default: ~/.local/bin)
#   STAND_REPO    git URL to clone (default: https://github.com/KodeLoad/stand.git)
#   STAND_BRANCH  branch to build (default: master)
#   STAND_MACOS_APP=1  on macOS, also link stand.app into ~/Applications

set -eu

STAND_DIR="${STAND_DIR:-$HOME/.local/share/stand}"
STAND_BIN="${STAND_BIN:-$HOME/.local/bin}"
STAND_REPO="${STAND_REPO:-https://github.com/KodeLoad/stand.git}"
STAND_BRANCH="${STAND_BRANCH:-master}"

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

need() {
    command -v "$1" >/dev/null 2>&1 || die "$1 is required but was not found. $2"
}

need git "Install git and try again."
need go "Install Go from https://go.dev/doc/install and try again."
need cc "Install a C compiler (on macOS: xcode-select --install) and try again."

if [ -d "$STAND_DIR/.git" ]; then
    info "Updating $STAND_DIR"
    git -C "$STAND_DIR" fetch --depth 1 origin "$STAND_BRANCH"
    git -C "$STAND_DIR" checkout -q -B "$STAND_BRANCH" FETCH_HEAD
elif [ -e "$STAND_DIR" ]; then
    die "$STAND_DIR exists and is not a git checkout. Remove it or set STAND_DIR."
else
    info "Cloning $STAND_REPO into $STAND_DIR"
    mkdir -p "$(dirname "$STAND_DIR")"
    git clone --depth 1 --branch "$STAND_BRANCH" "$STAND_REPO" "$STAND_DIR"
fi

cd "$STAND_DIR"
info "Building (the first build downloads dependencies and takes a few minutes)"
./dev.sh build

# stand is installed as "stand" so it never replaces an existing kitty.
info "Linking stand into $STAND_BIN"
mkdir -p "$STAND_BIN"
ln -sf "$STAND_DIR/kitty/launcher/stand" "$STAND_BIN/stand"
# stand's kitten uses stand's settings folder, so only add it when kitty is not
# installed, otherwise kitty would start using stand's kitten. Inside stand,
# any kitten uses stand's settings, and stand +kitten always works.
existing_kitten="$(command -v kitten 2>/dev/null || true)"
existing_kitty="$(command -v kitty 2>/dev/null || true)"
if [ "$existing_kitten" = "$STAND_BIN/kitten" ] || {
    [ -z "$existing_kitten" ] && [ -z "$existing_kitty" ] &&
    [ ! -e /Applications/kitty.app ] && [ ! -e "$HOME/Applications/kitty.app" ]
}; then
    ln -sf "$STAND_DIR/kitty/launcher/kitten" "$STAND_BIN/kitten"
else
    info "kitty is installed, so kitten is left as it is (use: stand +kitten)"
fi

if [ "$(uname)" = "Darwin" ] && [ "${STAND_MACOS_APP:-0}" = "1" ]; then
    mkdir -p "$HOME/Applications"
    if [ -e "$HOME/Applications/stand.app" ] && [ ! -L "$HOME/Applications/stand.app" ]; then
        die "$HOME/Applications/stand.app already exists and is not a link to stand. Remove it and re-run."
    fi
    ln -sfn "$STAND_DIR/kitty/launcher/kitty.app" "$HOME/Applications/stand.app"
    info "Linked $HOME/Applications/stand.app"
fi

info "Installed $("$STAND_BIN/stand" --version)"
case ":$PATH:" in
    *":$STAND_BIN:"*) ;;
    *) info "Add $STAND_BIN to your PATH to run stand from anywhere." ;;
esac
