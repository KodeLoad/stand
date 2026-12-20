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
#   STAND_APP=0   do not add stand to ~/Applications (macOS) or to the
#                 applications menu (Linux)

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

# On macOS, put a copy of the built app in ~/Applications as stand.app, so
# Finder, Launchpad, Spotlight and the Dock all find it: they skip symlinked
# apps. The copy still runs the code in STAND_DIR, so it only needs replacing
# when the launcher itself is rebuilt, which every run of the installer does.
# An existing stand.app is replaced only if it is stand's own, or a link to it
# (as earlier versions of the installer made).
install_macos_app() {
    apps="$HOME/Applications"
    app="$apps/stand.app"
    built="$STAND_DIR/kitty/launcher/kitty.app"
    [ -d "$built" ] || die "$built was not built"
    if [ -e "$app" ] && [ ! -L "$app" ] &&
        [ "$(defaults read "$app/Contents/Info" CFBundleIdentifier 2>/dev/null)" != "net.kodeload.stand" ]; then
        die "$app already exists and is not stand. Remove it and re-run, or set STAND_APP=0."
    fi
    mkdir -p "$apps"
    tmp="$apps/.stand.app.installing"
    rm -rf "$tmp"
    ditto "$built" "$tmp"
    # macOS refuses to open an unsigned app whose Info.plist has LSEnvironment
    # (error -54), which is the case on Intel, where the linker does not sign
    # what it builds. An ad-hoc signature is enough. Nested code goes first.
    for code in "$tmp/Contents/MacOS/kitten" "$tmp/Contents/kitty-quick-access.app" "$tmp"; do
        codesign --force --sign - "$code" 2>/dev/null || die "Could not sign $code"
    done
    rm -rf "$app"
    mv "$tmp" "$app"
    # Tell Launch Services about the new copy straight away
    lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
    [ -x "$lsregister" ] && "$lsregister" -f "$app" >/dev/null 2>&1 || true
    info "Added stand.app to $apps"
}

# A desktop entry string value, with backslashes escaped
desktop_string() {
    printf '%s' "$1" | sed 's/\\/\\\\/g'
}

# A desktop entry Exec argument: quoted, with the quoting escapes and then the
# string escapes applied, as the Desktop Entry spec requires
desktop_exec_arg() {
    q="$(printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/`/\\`/g' -e 's/\$/\\$/g' -e 's/%/%%/g')"
    desktop_string "\"$q\""
}

# Write the desktop entry $1 from stdin, unless a file the installer did not
# write is already there. Entries the installer writes carry X-Stand-Installer.
# The installer never writes links, so a link there, even a broken one, is kept.
write_desktop_entry() {
    if [ -L "$1" ] || { [ -e "$1" ] && ! grep -q '^X-Stand-Installer=true$' "$1"; }; then
        info "$1 was not written by the installer, so it is left as it is"
        cat >/dev/null
        return
    fi
    cat >"$1.installing"
    mv "$1.installing" "$1"
}

# Remove the desktop entry $1 if the installer wrote it
remove_own_desktop_entry() {
    if [ -f "$1" ] && [ ! -L "$1" ] && grep -q '^X-Stand-Installer=true$' "$1"; then
        rm -f "$1"
    fi
}

# On Linux, add stand to the applications menu, with the same entries as
# stand's Linux package (setup.py, create_linux_bundle_gunk) but with full
# paths, since ~/.local/bin is often not on PATH for the desktop session.
install_linux_desktop_entries() {
    apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
    exe="$STAND_DIR/kitty/launcher/stand"
    # The Desktop Entry spec does not allow "=" in the program path of Exec,
    # even quoted. Entries from an earlier install elsewhere are removed, so the
    # menu does not keep starting that one.
    case "$exe" in
        *=*)
            remove_own_desktop_entry "$apps/stand.desktop"
            remove_own_desktop_entry "$apps/stand-open.desktop"
            info "$STAND_DIR contains \"=\", which an applications menu entry cannot run from, so stand was not added to the menu"
            return
            ;;
    esac
    mkdir -p "$apps"
    exec_exe="$(desktop_exec_arg "$exe")"
    try_exe="$(desktop_string "$exe")"
    icon="$(desktop_string "$STAND_DIR/logo/stand.png")"
    write_desktop_entry "$apps/stand.desktop" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=stand
GenericName=Terminal emulator
Comment=Summon Terminal Agents, Never Disconnect
TryExec=$try_exe
StartupNotify=true
StartupWMClass=stand
Exec=$exec_exe
Icon=$icon
Categories=System;TerminalEmulator;
X-TerminalArgExec=--
X-TerminalArgTitle=--title
X-TerminalArgAppId=--class
X-TerminalArgDir=--working-directory
X-TerminalArgHold=--hold
X-Stand-Installer=true
EOF
    write_desktop_entry "$apps/stand-open.desktop" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=stand URL Launcher
GenericName=Terminal emulator
Comment=Open URLs with stand
StartupNotify=true
TryExec=$try_exe
Exec=$exec_exe +open %U
Icon=$icon
Categories=System;TerminalEmulator;
NoDisplay=true
MimeType=image/*;application/x-sh;application/x-shellscript;inode/directory;text/*;x-scheme-handler/kitty;x-scheme-handler/ssh;
X-Stand-Installer=true
EOF
    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database "$apps" >/dev/null 2>&1 || true
    fi
    info "Added stand to the applications menu ($apps)"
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

    if [ "${STAND_APP:-1}" != "0" ]; then
        case "$(uname)" in
            Darwin) install_macos_app ;;
            Linux) install_linux_desktop_entries ;;
        esac
    fi

    info "Installed $("$STAND_BIN/stand" --version)"
    case ":$PATH:" in
        *":$STAND_BIN:"*) ;;
        *) info "Add $STAND_BIN to your PATH to run stand from anywhere." ;;
    esac
}

main "$@"
