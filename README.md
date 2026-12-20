<p align="center"><img src="logo/stand.png" alt="stand icon" width="120"></p>

# stand

**S**ummon **T**erminal **A**gents, **N**ever **D**isconnect.

stand is a terminal that keeps your sessions, including Claude Code
conversations, across restarts and crashes. It is a fork of
[kitty](https://github.com/kovidgoyal/kitty), the fast, feature-rich,
GPU-based terminal, and installs next to kitty without replacing it.

- **Picks up where you left off:** windows, tabs, splits and working
  directories come back when stand starts again.
- **Resumes Claude Code:** conversations reopen in the same tabs and splits.
- **Its own app:** run it as `stand`, with its own icon and macOS app, and by
  default its own settings folder. Your kitty setup stays as it is.

```sh
curl -fsSL https://raw.githubusercontent.com/KodeLoad/stand/master/install.sh | sh
```

See [Installation](#installation) for what this does, and the other ways to
install stand.

stand is regularly synced with upstream kitty, so
[kitty's documentation](https://sw.kovidgoyal.net/kitty/) covers everything
else, from configuration to kittens. Report stand bugs in
[Issues](https://github.com/KodeLoad/stand/issues) and ask questions in
[Discussions](https://github.com/KodeLoad/stand/discussions). If something
also happens in kitty itself, report it
[to kitty](https://github.com/kovidgoyal/kitty/issues) instead. stand is built
on Kovid Goyal's work on kitty: if you find it useful, consider
[supporting kitty](https://sw.kovidgoyal.net/kitty/support.html).

## What stand adds to kitty

### Restore the last session on startup

This is on by default. To always start fresh instead, add this to
`kitty.conf`:

```
restore_last_session no
```

- Quitting stand, or closing its last OS window, asks whether to save the
  session. A plain `stand` launch then restores it, including OS window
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
`claude --resume <session id>`, so after stand is closed or crashes the same
conversations come back in the same tabs and splits. Session ids are read from
`~/.claude/sessions` (or `$CLAUDE_CONFIG_DIR`). Only interactive sessions are
resumed, and the original arguments, such as an initial prompt, are not run
again.

### Pick your icon

stand comes with twelve icons. Choose one in `kitty.conf`:

```
app_icon star
```

<table>
  <tr>
    <td align="center"><img src="logo/stand-icons/manifestation.png" alt="manifestation icon" width="96"><br><code>manifestation</code></td>
    <td align="center"><img src="logo/stand-icons/manga.png" alt="manga icon" width="96"><br><code>manga</code></td>
    <td align="center"><img src="logo/stand-icons/minimal.png" alt="minimal icon" width="96"><br><code>minimal</code> (default)</td>
    <td align="center"><img src="logo/stand-icons/arrow.png" alt="arrow icon" width="96"><br><code>arrow</code></td>
  </tr>
  <tr>
    <td align="center"><img src="logo/stand-icons/brush.png" alt="brush icon" width="96"><br><code>brush</code></td>
    <td align="center"><img src="logo/stand-icons/retro.png" alt="retro icon" width="96"><br><code>retro</code></td>
    <td align="center"><img src="logo/stand-icons/time-stop.png" alt="time-stop icon" width="96"><br><code>time-stop</code></td>
    <td align="center"><img src="logo/stand-icons/ability.png" alt="ability icon" width="96"><br><code>ability</code></td>
  </tr>
  <tr>
    <td align="center"><img src="logo/stand-icons/world.png" alt="world icon" width="96"><br><code>world</code></td>
    <td align="center"><img src="logo/stand-icons/chain.png" alt="chain icon" width="96"><br><code>chain</code></td>
    <td align="center"><img src="logo/stand-icons/mask.png" alt="mask icon" width="96"><br><code>mask</code></td>
    <td align="center"><img src="logo/stand-icons/star.png" alt="star icon" width="96"><br><code>star</code></td>
  </tr>
</table>

You can also give a path to your own image, for example `app_icon
~/Pictures/my-icon.png`. A `kitty.app.png` (or `kitty.app.icns` on macOS) in
the settings folder still overrides it. On macOS the Dock shows the new icon
after stand restarts. The icons live in [logo/stand-icons](logo/stand-icons).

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

This clones the source into `~/.local/share/stand`, builds it and links `stand`
into `~/.local/bin`. It also adds stand as an app: `stand.app` in
`~/Applications` on macOS, so it shows up in Finder, Launchpad, Spotlight and
the Dock, and an entry in the applications menu on Linux. Run the same command
again to update. Put `STAND_APP=0` before `sh` to install only the `stand`
command. See the top of [install.sh](install.sh) for the other options.

### Already have kitty?

stand installs next to it without replacing anything:

- You run it as `stand`; `kitty` stays your existing kitty.
- On macOS it is a separate app, `stand.app`, with its own bundle ID.
- Its settings live in `~/.config/stand` by default. The first time stand
  starts, it copies your kitty settings folder there, so it starts out looking
  like your kitty. After that the two are independent. The exception is
  `KITTY_CONFIG_DIRECTORY`: stand uses it too, so if it points to kitty's
  settings folder, stand shares kitty's settings and changes affect both.
- The installer adds `kitten` only when kitty isn't installed, so kitty keeps
  its own. If you install kitty later, the next run of the installer removes
  stand's `kitten` again. Inside stand windows, any `kitten` you run uses stand's settings,
  and `stand +kitten <name>` always runs stand's.
- `--single-instance` and the quick access terminal keep stand and kitty
  separate: a stand launch never opens a window in a running kitty.

### Manual install

```sh
git clone https://github.com/KodeLoad/stand.git && cd stand
./dev.sh build
```

This downloads pre-built copies of kitty's main dependencies and builds stand
against them. Run it with `kitty/launcher/stand`, and link it into your `PATH`
so `stand` launches from anywhere:

```sh
ln -s "$PWD/kitty/launcher/stand" ~/.local/bin/
```

The build expects the source to stay where it was built. If you move the
directory, run `make clean && ./dev.sh build`. Run `./dev.sh deps` now and
then to pick up updated dependencies.

### macOS app

Packaging needs Python 3.12 or newer as `python3`; the source build above
does not.

```sh
make app
```

This creates `kitty.app` in the repository root. It shows up as stand in the
Dock and menus; rename it to `stand.app` and move it to `/Applications`. It is
unsigned, so features such as notifications will not work unless you sign it
yourself.

### Linux package

```sh
make linux-package
```

This stages stand in `linux-package/`, including `bin/stand` and a
`stand.desktop` entry. The staged tree also contains `bin/kitty`, `bin/kitten`
and `lib/kitty`, so do not copy it over a prefix that has kitty in it, such as
`/usr`. Give it a folder of its own and expose only the `stand` command, its
desktop entries and its icon:

```sh
sudo cp -a linux-package /opt/stand
sudo ln -s /opt/stand/bin/stand /usr/local/bin/stand
sudo mkdir -p /usr/local/share/applications /usr/local/share/icons/hicolor/128x128/apps
sudo cp /opt/stand/share/applications/stand*.desktop /usr/local/share/applications/
sudo cp /opt/stand/share/icons/hicolor/128x128/apps/stand.png /usr/local/share/icons/hicolor/128x128/apps/
```

### Updating

```sh
git pull && ./dev.sh build
```

See [docs/build.rst](docs/build.rst) for more build options.

## Development

```sh
./dev.sh build --debug
./test.py
```
