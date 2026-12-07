# stand: its own identity — design

## Intent

stand must install and run side by side with an existing kitty without either
one taking over the other: its own command, its own app, its own settings and
icon. It stays kitty-compatible underneath so kitty-aware tools keep working and
merges from upstream kitty stay cheap.

## Goals

- `stand` command on `PATH`, next to (not replacing) any installed `kitty`.
- macOS: `stand.app`, menus and Dock say "stand", bundle ID `net.kodeload.stand`
  (quick access: `net.kodeload.stand-quick-access`), so it never collides with
  `net.kovidgoyal.kitty`.
- Linux package: `stand.desktop`, window class `stand`.
- Own settings folder `~/.config/stand` (and `~/Library/Preferences/stand`,
  `$XDG_CONFIG_HOME/stand`), own cache folder (`~/.cache/stand`,
  `~/Library/Caches/stand`).
- First run: if `~/.config/stand` has no `kitty.conf` but the kitty settings
  folder does, copy the kitty settings folder over once.
- `stand --version` says stand and the kitty version it is based on.
- Built-in icons from the user's concept sheet (all 12 concepts, A–L); the
  person using stand picks one with an `app_icon` setting.

## Non-goals

- Renaming the wire level: `xterm-kitty` terminfo, `KITTY_*` environment
  variables (including `KITTY_CONFIG_DIRECTORY`), shell integration, kitty
  protocols, `kitten`.
- Renaming the settings file: it stays `kitty.conf` inside `~/.config/stand`,
  because the docs and kittens such as `choose_fonts` write to that name.

## Anti-goals

- Breaking kitty-aware tools (Neovim, `kitten ssh`, remote control, image
  viewers) that detect kitty through terminfo or environment variables.
- A rename spread so widely that every upstream merge conflicts.
- Silently reading or writing `~/.config/kitty` when stand was launched from
  Finder, the Dock or Spotlight.

## Constraints found in the code

- kitty's C, Go and Python code find each other by looking for a sibling binary
  literally named `kitty` (`kitty/constants.py` `kitty_exe`,
  `tools/utils/paths.go` `KittyExe`, `kitty/launcher/main.c`). The real binary
  therefore stays `kitty`; `stand` is a link to it.
- `appname` in `kitty/constants.py` also decides the launcher binary's file
  name in `setup.py`, so it must stay `kitty`. A new, separate constant carries
  the stand name.
- The settings folder name `kitty` is hardcoded in three resolvers:
  `kitty/launcher/utils.h` (`is_dir_ok_for_config`, `get_config_dir`),
  `tools/utils/paths.go` (`ConfigDirForName`, `CacheDir`) and
  `kitty/constants.py` (`cache_dir`). Python gets the config dir from the C
  launcher.
- The macOS app name in menus comes from `CFBundleName` in the bundle plist
  (`kitty/cocoa_window.m`), which `setup.py` builds.

## Approaches

1. **Change the folder and bundle names in code (chosen).** One `stand` name
   constant per language replaces the hardcoded folder name in the three
   resolvers; `setup.py` names the app bundle, bundle ID and desktop file
   `stand`. Works no matter how stand is launched. About six small, local
   edits, so merges rarely conflict.
2. **Wrapper script only.** A `stand` script sets `KITTY_CONFIG_DIRECTORY` and
   runs kitty. No source edits, but launching from Finder/Dock bypasses it and
   silently uses `~/.config/kitty`. Rejected: defeats the point.
3. **Full rename** of everything including the wire level. Rejected earlier:
   breaks kitty-aware tools and makes upstream merges painful.

## Design

- Name constants: `brand_name = 'stand'` in `kitty/constants.py`, a matching
  constant in Go (`tools/utils`) and a `#define` in the C launcher. Folder
  lookups use it instead of `"kitty"`; file names (`kitty.conf`) do not change.
- First-run migration lives in the C launcher's `get_config_dir`, the one place
  every launch path goes through: when falling through to creating
  `$XDG_CONFIG_HOME/stand` and it has no `kitty.conf`, copy the kitty settings
  folder found by the original lookup, if any. `KITTY_CONFIG_DIRECTORY` still
  overrides everything and skips migration.
- Build: `stand` link next to `kitty` in `kitty/launcher/` and in
  `linux-package/bin`; `kitty.app` built as `stand.app` with `CFBundleName`,
  `CFBundleDisplayName` = `stand` and bundle ID `net.kodeload.stand`; Linux
  desktop file `stand.desktop` with `StartupWMClass=stand`; default window
  class `stand`.
- `--version` (C launcher and Python): `stand <version> (based on kitty)`.
- `install.sh` links `stand` and `kitten` into `STAND_BIN` (no longer
  `kitty`, so it never shadows an installed kitty) and, with
  `STAND_MACOS_APP=1`, `stand.app` into `~/Applications`. README updated to
  match, including an "Already have kitty?" note.
- Icons: all 12 concepts from `STAND Terminal_ Neon Concept Showcase.png`
  ship in `logo/stand-icons/<name>.png` (names: `manifestation`, `manga`,
  `minimal`, `arrow`, `brush`, `retro`, `time-stop`, `ability`, `world`,
  `chain`, `mask`, `star`). New `kitty.conf` option `app_icon` (default
  `minimal`) takes one of those names or a path to an image. It feeds kitty's
  existing custom-icon path (`get_custom_window_icon` in `kitty/utils.py`),
  which already sets the macOS app/Dock icon and the window icon on Linux. A
  `kitty.app.png`/`.icns` in the settings folder still takes precedence, as in
  kitty. The default icon is also the bundle's built-in icon and the Linux
  desktop icon. The sheet's icons are about 130px, so these are placeholders
  until full-resolution files exist; replacing a PNG needs no code change.

## Left to the builder

- Exact Go and C helper names and where the shared constant lives.
- How the migration copies the folder (recursive copy, skipping sockets).
- Tests: config-dir resolution (stand folder, migration once, override by
  `KITTY_CONFIG_DIRECTORY`), version string, bundle plist values, using the
  existing `./test.py` suite.
