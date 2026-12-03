# stand

**S**ummon **T**erminal **A**gents, **N**ever **D**isconnect.

stand is a fork of [kitty](https://github.com/kovidgoyal/kitty), the fast,
feature-rich, cross-platform, GPU based terminal. It keeps your terminal
sessions, including Claude Code conversations, across restarts and crashes.

For general kitty usage, see [the kitty website](https://sw.kovidgoyal.net/kitty/).

[![Build status](https://github.com/kovidgoyal/kitty/workflows/CI/badge.svg)](https://github.com/kovidgoyal/kitty/actions?query=workflow%3ACI)

[Frequently Asked Questions](https://sw.kovidgoyal.net/kitty/faq/)

To ask other questions about kitty usage, use either the [discussions on GitHub](https://github.com/kovidgoyal/kitty/discussions/) or the
[Reddit community](https://www.reddit.com/r/KittyTerminal)

## About this fork

**stand** (Summon Terminal Agents, Never Disconnect) is the
[KodeLoad](https://github.com/KodeLoad/stand) fork of
[kitty](https://github.com/kovidgoyal/kitty). It is regularly synced with
upstream and adds the following changes on top.

### Restore the last session on startup

Add this to `kitty.conf`:

```
restore_last_session yes
```

- Quitting kitty, or closing its last OS window, asks whether to save the
  session. A plain `kitty` launch then restores it, including OS window
  geometry.
- The session is also saved in the background every
  `restore_last_session_interval` seconds when something has changed, so it
  survives crashes.
- Only foreground programs listed in `restore_last_session_programs` (common
  editors, pagers, system monitors, `ssh` and `claude` by default) are
  restarted. Other windows come back as a shell in the same working directory,
  so commands are never re-run unexpectedly.
- Instances started with a command, `--session` or `startup_session` neither
  restore nor overwrite the saved session.
- `save_as_session` gains an `--allow-foreground-process` option.

See [docs/sessions.rst](docs/sessions.rst) for the full details.

### Resume Claude Code conversations

Windows running [Claude Code](https://claude.com/claude-code) are saved as
`claude --resume <session id>`, so after kitty is closed or crashes the same
conversations come back in the same tabs and splits. Session ids are read from
`~/.claude/sessions` (or `$CLAUDE_CONFIG_DIR`). Only interactive sessions are
resumed, and the original arguments, such as an initial prompt, are not run
again.

### Kittens ported to Go

The `resize_window`, `broadcast` and `remote_file` kittens are implemented in
Go instead of Python.

## Installation

There are no pre-built binaries of this fork, so install it from source. You
need git, a C compiler and [Go](https://go.dev/doc/install). On Linux you also
need the X11 and DBUS development libraries.

### Quick install

```sh
curl -fsSL https://raw.githubusercontent.com/KodeLoad/stand/master/install.sh | sh
```

This clones the source into `~/.local/share/stand`, builds it and links `kitty`
and `kitten` into `~/.local/bin`. Run the same command again to update. On
macOS, put `STAND_MACOS_APP=1` before `sh` to also add `kitty.app` to
`~/Applications`. See the top of [install.sh](install.sh) for the other options.

### Manual install

```sh
git clone https://github.com/KodeLoad/stand.git && cd stand
./dev.sh build
```

This downloads pre-built copies of kitty's main dependencies and builds kitty
against them. Run it with `kitty/launcher/kitty`, and link it into your `PATH`
so `kitty` and `kitten` launch from anywhere:

```sh
ln -s "$PWD/kitty/launcher/kitty" "$PWD/kitty/launcher/kitten" ~/.local/bin/
```

The build expects the source to stay where it was built. If you move the
directory, run `make clean && ./dev.sh build`. Run `./dev.sh deps` now and
then to pick up updated dependencies.

### macOS app

```sh
make app
```

This creates `kitty.app` in the repository root, which you can move to
`/Applications`. It is unsigned, so features such as notifications will not
work unless you sign it yourself.

### Linux package

```sh
make linux-package
```

This stages kitty in `linux-package/`. Copy its contents into `/usr` (or
another prefix) to install it system-wide.

### Updating

```sh
git pull && ./dev.sh build
```

See [docs/build.rst](docs/build.rst) for more build options.

## Development

```sh
make debug
./test.py
```

<details>
<summary>Packaging status in various repositories</summary>

[![Packaging status](https://repology.org/badge/vertical-allrepos/kitty-terminal.svg?columns=3&header=kitty)](https://repology.org/project/kitty-terminal/versions)

</details>
