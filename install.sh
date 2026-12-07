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

# Everything runs from main, called on the last line, so a download cut off
# part-way runs nothing instead of half a script.

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

need() {
    command -v "$1" >/dev/null 2>&1 || die "$1 is required but was not found. $2"
}

# Relative paths are taken from the folder the installer was started in
absolute() {
    case "$1" in
        /*) printf '%s\n' "$1" ;;
        *) printf '%s\n' "$PWD/$1" ;;
    esac
}

# True if a command named $1 that is not stand's own is on PATH. Inside stand
# windows, stand's launcher folder (with its own kitty and kitten) comes first
# on PATH, so every entry is checked, comparing files rather than path text.
on_path_outside_stand() {
    launcher="$STAND_DIR/kitty/launcher"
    old_ifs=$IFS
    IFS=:
    set -f
    for dir in $PATH; do
        f="${dir:-.}/$1"
        if [ -f "$f" ] && [ -x "$f" ] && ! [ "$f" -ef "$launcher/$1" ] &&
            ! [ "$f" -ef "$launcher/kitty.app/Contents/MacOS/$1" ]; then
            IFS=$old_ifs
            set +f
            return 0
        fi
    done
    IFS=$old_ifs
    set +f
    return 1
}

kitty_installed() {
    on_path_outside_stand kitty ||
        [ -e /Applications/kitty.app ] || [ -e "$HOME/Applications/kitty.app" ]
}

main() {
    STAND_DIR="$(absolute "${STAND_DIR:-$HOME/.local/share/stand}")"
    STAND_BIN="$(absolute "${STAND_BIN:-$HOME/.local/bin}")"
    STAND_REPO="${STAND_REPO:-https://github.com/KodeLoad/stand.git}"
    STAND_BRANCH="${STAND_BRANCH:-master}"

    need git "Install git and try again."
    need go "Install Go from https://go.dev/doc/install and try again."
    need cc "Install a C compiler (on macOS: xcode-select --install) and try again."

    if [ -d "$STAND_DIR/.git" ]; then
        origin="$(git -C "$STAND_DIR" remote get-url origin 2>/dev/null || true)"
        [ "$origin" = "$STAND_REPO" ] ||
            die "$STAND_DIR is a checkout of ${origin:-an unknown repository}, not $STAND_REPO. Set STAND_REPO to it, or remove $STAND_DIR."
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
    # stand's kitten uses stand's settings folder, so only add it when kitty is
    # not installed, otherwise kitty would start using stand's kitten. Inside
    # stand, any kitten uses stand's settings, and stand +kitten always works.
    # A kitten already in STAND_BIN is replaced only if it is stand's own link,
    # and stand's own link is removed if kitty was installed since.
    stand_kitten="$STAND_DIR/kitty/launcher/kitten"
    if [ -L "$STAND_BIN/kitten" ] && [ "$(readlink "$STAND_BIN/kitten")" = "$stand_kitten" ]; then
        if kitty_installed; then
            rm -f "$STAND_BIN/kitten"
            info "kitty is installed, so stand's kitten was removed from $STAND_BIN (use: stand +kitten)"
        else
            ln -sf "$stand_kitten" "$STAND_BIN/kitten"
        fi
    elif [ ! -e "$STAND_BIN/kitten" ] && [ ! -L "$STAND_BIN/kitten" ] &&
        ! on_path_outside_stand kitten && ! kitty_installed; then
        ln -s "$stand_kitten" "$STAND_BIN/kitten"
    else
        info "kitty or another kitten is installed, so kitten is left as it is (use: stand +kitten)"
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
}

main "$@"
