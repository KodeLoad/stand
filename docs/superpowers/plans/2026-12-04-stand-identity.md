# stand Identity Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give stand its own command, app identity, settings folder and cache folder so it installs and runs next to an existing kitty, while staying kitty-compatible underneath.

**Architecture:** One `brand_name = 'stand'` constant in `kitty/constants.py` is the single source. `setup.py` passes it to the C launcher as `-DBRAND_NAME`, `gen/go_code.py` emits it as `kitty.BrandName` for Go. The three settings/cache folder resolvers (C, Go, Python) use it instead of the literal `"kitty"`; the C launcher also migrates the kitty settings folder once. `appname` stays `'kitty'` because it names the real binary that kitty's parts look each other up by.

**Tech Stack:** C (launcher), Go (kittens/tools), Python (kitty, setup.py), POSIX sh (install.sh).

**Spec:** `docs/superpowers/specs/2026-12-04-stand-identity-design.md`

## Global Constraints

- Build with `make debug`; test with `./test.py` or `./test.py <name>`; never `go test`, `pytest` or `go build` directly. Run `ruff check --fix` and `./test.py type-check` before each commit.
- `appname` in `kitty/constants.py` stays `'kitty'`. The real binary stays `kitty`; `stand` is a symlink to it.
- Settings file name stays `kitty.conf`. Folder name becomes `stand`.
- Do not rename: `xterm-kitty` terminfo, any `KITTY_*` environment variable (including `KITTY_CONFIG_DIRECTORY`, `KITTY_CACHE_DIRECTORY`), shell integration, `kitten`, protocols, `x-scheme-handler/kitty`.
- Bundle ID: `net.kodeload.stand`; quick access: `net.kodeload.stand-quick-access`. Bundle name and display name: `stand` / `stand-quick-access`.
- Version text: `stand <version> (based on kitty)`; tty form italicises `stand` and colours the version green, as today.
- Default OS window class (WM_CLASS / Wayland app id): `stand`.
- Linux desktop files: `stand.desktop` (`Name=stand`, `Exec=stand`, `TryExec=stand`, `Icon=stand`, `StartupWMClass=stand`) and `stand-open.desktop`.
- The on-disk bundle directory stays `kitty.app` (code in `kitty/cocoa_window.m:1222` and `kitty/constants.py:314` looks for that path). Users see `stand` via `CFBundleName`, and `install.sh` links it into `~/Applications` as `stand.app`. *(Refines the spec's "built as stand.app": same user-visible result, no edits to path-sniffing code.)*
- Migration runs when the stand settings folder has no `kitty.conf` and no `.migrated-from-kitty` marker, and no `KITTY_CONFIG_DIRECTORY` is set. A `stand` folder that already exists (e.g. created by a kitten) still gets the copy; files already in it are kept. The marker is written after the copy, so deleting `kitty.conf` later does not re-copy. *(Updated to match the final behavior.)*

## Review Focus

1. `~/.config/kitty` is itself a symlink (dotfile managers) → migration copies the target's contents; symlinks inside are recreated as symlinks; sockets/FIFOs are skipped. Test in Task 1.
2. Migration fails part-way (unreadable file) → stand still starts with the stand folder, prints one warning to stderr, and does not retry on the next launch. Test in Task 1.
3. `KITTY_CONFIG_DIRECTORY` set → used as-is, no `stand` folder created, nothing copied. Test in Task 1.
4. `XDG_CONFIG_HOME` set → stand folder is `$XDG_CONFIG_HOME/stand`, and kitty settings are found at `$XDG_CONFIG_HOME/kitty`. Test in Task 1.
5. A kitten runs before stand was ever launched → Go resolves `~/.config/stand` without error even though it does not exist. Test in Task 2.

---

### Task 1: Brand constant, C launcher settings folder and one-time migration

**Files:**
- Modify: `kitty/constants.py:23` (add `brand_name`)
- Modify: `setup.py:54` (read `brand_name` like `appname`), `setup.py:~1708` (add `-DBRAND_NAME`)
- Modify: `kitty/launcher/utils.h:191-240` (`is_dir_ok_for_config`, `get_config_dir`)
- Test: `kitty_tests/options.py` (alongside the existing `launcher` test, which drives `kitty +testing-launcher-code` and reads its `config_dir:` line)

**Interfaces:**
- Produces: `kitty.constants.brand_name: str = 'stand'`; C macro `BRAND_NAME` (string literal); `setup.py` module global `brand_name`.

- [ ] **Step 1: Write failing tests** `test_launcher_config_dir_stand` in `kitty_tests/options.py`. Each case runs `kitty_exe() +testing-launcher-code` with `HOME` and `XDG_CONFIG_HOME` pointed at a fresh temp dir, `KITTY_CONFIG_DIRECTORY` removed from env, and parses `config_dir`:
  - empty home → `config_dir == $XDG_CONFIG_HOME/stand`, folder exists and is empty.
  - `$XDG_CONFIG_HOME/kitty/kitty.conf` (`font_size 13`) plus `themes/a.conf` → `stand/kitty.conf` and `stand/themes/a.conf` exist with the same content; `kitty/` is unchanged.
  - `$XDG_CONFIG_HOME/kitty` is a symlink to `dotfiles/kitty` containing `kitty.conf`, and that folder holds a symlink `extra.conf -> ../shared.conf` → `stand/kitty.conf` is a regular file with the content; `stand/extra.conf` is a symlink with target `../shared.conf`.
  - a FIFO in `kitty/` → skipped, other files copied.
  - `stand/` already exists without `kitty.conf` → kitty settings are copied in; files already there are kept.
  - second launch after deleting `stand/kitty.conf` → nothing re-copied.
  - an unreadable `kitty/secret.conf` (mode 000; skip the case when running as root) → exit code 0, `config_dir` is the stand folder, stderr contains `stand: could not copy`.
  - `KITTY_CONFIG_DIRECTORY=<tmp>/custom` → `config_dir == <tmp>/custom`, and neither `stand/` nor a copy exists.
- [ ] **Step 2: Run** `make debug && ./test.py launcher_config_dir_stand` — expect FAIL (`config_dir` ends in `/kitty`).
- [ ] **Step 3: Implement.**
  - `kitty/constants.py`: `brand_name: str = 'stand'` directly under `appname`.
  - `setup.py`: `brand_name = re.search(r"^brand_name: str = '([^']+)'", constants, re.MULTILINE).group(1)` next to `appname`; `cppflags.append(f'-DBRAND_NAME="{brand_name}"')` next to `-DKITTY_VERSION`.
  - `utils.h`: `is_dir_ok_for_config(char *q, const char *name)` appends `/<name>/kitty.conf`; the lookup loop calls it with `BRAND_NAME`. In the fall-through branch, before `makedirs`, if the stand path does not exist: run the same location loop with `"kitty"` to find a kitty settings folder and, if found, create the stand folder and copy into it with `static bool copy_config_tree(const char *src, const char *dest)`: `realpath` the source root; regular files copied (mode preserved), directories recursed, symlinks recreated with the same target via `readlink`/`symlink`, anything else skipped. On any error print `stand: could not copy <path>: <strerror>` to stderr once and continue; return value only reports success.
- [ ] **Step 4: Run** `make debug && ./test.py launcher_config_dir_stand && ./test.py launcher` — expect PASS for both (fix any existing assertion in `launcher` that hardcodes a `/kitty` config path).
- [ ] **Step 5: Commit** `kitty/constants.py setup.py kitty/launcher/utils.h kitty_tests/options.py` — "Use a separate stand settings folder and copy kitty settings on first run".

### Task 2: Go and Python settings/cache folders

**Files:**
- Modify: `gen/go_code.py:~708` (emit `const BrandName string = "{kc.brand_name}"`)
- Modify: `tools/utils/paths.go:89-151` (`ConfigDirForName`, `CacheDir`)
- Modify: `kitty/constants.py:148-156` (`cache_dir`)
- Test: `tools/utils/paths_test.go` (create), `kitty_tests/check_build.py`

**Interfaces:**
- Consumes: `kitty.constants.brand_name` (Task 1).
- Produces: Go `kitty.BrandName` constant in the root `kitty` package.

- [ ] **Step 1: Write failing tests.**
  - `TestConfigDirUsesBrandName` (Go): with `HOME` and `XDG_CONFIG_HOME` set to `t.TempDir()` and `KITTY_CONFIG_DIRECTORY` unset (`t.Setenv` to empty), `ConfigDirForName("kitty.conf")` returns `$XDG_CONFIG_HOME/stand` and does not create it; with `KITTY_CONFIG_DIRECTORY` set it returns that path.
  - `TestCacheDirUsesBrandName` (Go): call the cache-dir computation with `XDG_CACHE_HOME` (Linux) set to a temp dir and assert it ends in `/stand`. Refactor `CacheDir`'s body into `func cache_dir_path() string` so the test can call it without the `sync.OnceValue` memo.
  - `test_cache_dir_brand` (Python, `check_build.py`): `os.path.basename(cache_dir()) == 'stand'` unless `KITTY_CACHE_DIRECTORY` is set.
- [ ] **Step 2: Run** `make debug && ./test.py ConfigDirUsesBrandName CacheDirUsesBrandName cache_dir_brand` — expect FAIL.
- [ ] **Step 3: Implement.** In `paths.go` import the root `kitty` package and replace the `"kitty"` folder literals in `ConfigDirForName` and `CacheDir` (including `~/Library/Caches/kitty`) with `kitty.BrandName`; leave `KittyExe`'s `"kitty"` alone. In `constants.py` `cache_dir()` use `brand_name` instead of `appname`.
- [ ] **Step 4: Run** the same command — expect PASS; then full `./test.py`.
- [ ] **Step 5: Commit** — "Use stand settings and cache folders in kitten and Python".

### Task 3: User-visible name: version, window class, macOS bundle, Linux desktop files

**Files:**
- Modify: `kitty/cli.py:321-329` (`version`)
- Modify: `kitty/launcher/main.c:427-432` (`--version`)
- Modify: `kitty/boss.py:526-561`, `kitty/tabs.py:2019` (default window class/name: `appname` → `brand_name`)
- Modify: `setup.py:2004-2012` (`macos_info_plist` naming, identifier, `CFBundleGetInfoString`), `setup.py:1814-1858` (desktop files, icon file names)
- Modify: `kitty/xdg.py:170` (`kitty_desktop_entry` returns `stand.desktop`)
- Test: `kitty_tests/check_build.py`

**Interfaces:**
- Consumes: `brand_name`, `BRAND_NAME` (Task 1).

- [ ] **Step 1: Write failing tests** in `check_build.py`:
  - `test_version_brand`: `subprocess.run([kitty_exe(), '--version'], capture_output=True)` stdout (not a tty) `== f'stand {str_version}{suffix} (based on kitty)\n'` (use `fast_data_types.KITTY_VERSION_SUFFIX`); `kitty.cli.version()` with escape codes stripped starts with `f'stand {str_version}'` and ends with `(based on kitty)`.
  - `test_default_wm_class`: the default class `boss.py` computes when no `--class` is given equals `'stand'` (assert on the expression's source of truth, e.g. a small `default_os_window_class()` helper in `kitty/constants.py` returning `brand_name`, used by boss/tabs).
  - `test_macos_plist_identity` (macOS only, skip otherwise): read `kitty/launcher/kitty.app/Contents/Info.plist` with `plistlib`; `CFBundleName == CFBundleDisplayName == 'stand'`, `CFBundleIdentifier == 'net.kodeload.stand'`.
- [ ] **Step 2: Run** `make debug && ./test.py version_brand default_wm_class macos_plist_identity` — expect FAIL.
- [ ] **Step 3: Implement** to the Global Constraints values. `version()` drops "created by Kovid Goyal" and appends `(based on kitty)`; the C launcher prints the same text in both tty and non-tty forms. `macos_info_plist` uses `brand_name` for names and `f'net.kodeload.{brand_name}'` for the identifier; `CFBundleGetInfoString='stand - Summon Terminal Agents, Never Disconnect. Based on kitty.'`; keep copyright line. Desktop files and icons are written as `stand.desktop`, `stand-open.desktop`, `stand.png`, `stand.svg` (copied from `logo/kitty.*` until Task 5).
- [ ] **Step 4: Run** the same tests — PASS; on Linux also `python3 setup.py linux-package` and check `linux-package/share/applications/stand.desktop` contains `StartupWMClass=stand`.
- [ ] **Step 5: Commit** — "Show stand as the app name, version and window class".

### Task 4: `stand` command and installer

**Files:**
- Modify: `setup.py` `build_launcher` (after the `kitty` launcher is in place, `os.symlink('kitty', <launcher_dir>/stand)`, replacing any existing link) and `create_linux_bundle_gunk`/linux-package (`bin/stand -> kitty`)
- Modify: `.gitignore` (`kitty/launcher/stand`)
- Modify: `install.sh`, `README.md`
- Test: `kitty_tests/check_build.py`

- [ ] **Step 1: Write failing test** `test_stand_command`: `os.path.join(os.path.dirname(kitty_exe()), 'stand')` is a symlink resolving to the same file as `kitty_exe()`, and running it with `--version` prints the Task 3 version line.
- [ ] **Step 2: Run** `make debug && ./test.py stand_command` — FAIL.
- [ ] **Step 3: Implement** the symlinks. `install.sh`: link `stand` and `kitten` (not `kitty`) into `STAND_BIN`; final message uses `"$STAND_BIN/stand" --version`; with `STAND_MACOS_APP=1` link `kitty/launcher/kitty.app` as `~/Applications/stand.app` (same refuse-if-not-a-link rule, now for `stand.app`); update the header comment. `README.md`: commands become `stand`; add an "Already have kitty?" subsection under Installation: stand installs as `stand`, keeps its settings in `~/.config/stand` (copied from kitty's on first launch), and never replaces an existing `kitty`; the `kitten` link may shadow kitty's own `kitten`, which is compatible.
- [ ] **Step 4: Verify.** `./test.py stand_command` PASS. Then the end-to-end installer run from the earlier session: `STAND_REPO=$PWD STAND_DIR=<scratch>/src STAND_BIN=<scratch>/bin HOME=<scratch>/home STAND_MACOS_APP=1 sh install.sh` exits 0, `<scratch>/bin/stand --version` prints the stand line, `<scratch>/bin/kitty` does not exist, `<scratch>/home/Applications/stand.app` is a link. Open it once (`open <link>`) and confirm the menu bar reads "stand".
- [ ] **Step 5: Commit** — "Install stand as its own command next to kitty".

### Task 5: Built-in icons and the `app_icon` setting

**Files:**
- Create: `logo/stand-icons/{manifestation,manga,minimal,arrow,brush,retro,time-stop,ability,world,chain,mask,star}.png` (cropped from the rounded app-icon tiles of `STAND Terminal_ Neon Concept Showcase.png`, row 1 = A–F, row 2 = G–L; square, transparent outside the rounded tile is not required)
- Create: `logo/stand.icns` (from `minimal.png` via `sips` + `iconutil`), `logo/stand.png` (copy of `minimal.png`)
- Modify: `kitty/options/definition.py` (new option next to the `restore_last_session` block), then regenerate `kitty/options/parse.py` / `types.py` the same way commit `f86dbfafe` did
- Modify: `kitty/utils.py:1214-1227` (`get_custom_window_icon`), `kitty/constants.py` (`stand_icons_dir`)
- Modify: `setup.py` (`create_macos_app_icon` and Linux icon copies use `logo/stand.*` instead of `logo/kitty.*`)
- Modify: `README.md` (an "Icon" subsection: the 12 names, the setting, the override file)
- Test: `kitty_tests/options.py`, `kitty_tests/check_build.py`

**Interfaces:**
- Consumes: `brand_name` (Task 1); Task 3 already writes `stand.png`/`stand.svg` for Linux — switch its source to `logo/stand.png` here and drop the `.svg` copy (no stand SVG exists).
- Produces: option `app_icon: str` (default `'minimal'`); `kitty.constants.stand_icons_dir: str`; `kitty.utils.resolve_app_icon(value: str) -> str | None`.

- [ ] **Step 1: Write failing tests.**
  - `test_app_icon_option` (`options.py`): parsing `app_icon star` gives `'star'`; default is `'minimal'`.
  - `test_resolve_app_icon` (`check_build.py`): each of the 12 names resolves to an existing file under `stand_icons_dir`; an absolute path to an existing PNG resolves to itself; `~/x.png` is expanded; a relative path is resolved against `config_dir`; an unknown name or missing file returns `None`.
  - `test_stand_icons_shipped` (`check_build.py`): all 12 PNGs exist, are square, and at least 100×100 (read the PNG header, no PIL).
- [ ] **Step 2: Run** `make debug && ./test.py app_icon_option resolve_app_icon stand_icons_shipped` — FAIL.
- [ ] **Step 3: Implement.**
  - Crop the 12 tiles (`sips --cropOffset`/`-c` or Python with only the stdlib is not practical; `sips` is fine on macOS, and the PNGs are committed so Linux never re-crops). Generate `stand.icns` with an iconset at 16/32/128/256/512 (+@2x) from `minimal.png`.
  - Option text: names the 12 built-in icons, says a path may be given instead, that `kitty.app.png`/`kitty.app.icns` in the config folder overrides it, and that on macOS the Dock picks up a change after stand restarts.
  - `get_custom_window_icon()`: unchanged precedence for the override files; otherwise `resolve_app_icon(get_options().app_icon)` and its mtime. A `None` result logs `stand: unknown app_icon <value>, using default` once and falls back to `minimal`.
- [ ] **Step 4: Verify.** Tests PASS and full `./test.py` passes. Manually: set `app_icon star` in `~/.config/stand/kitty.conf`, start stand, Dock shows the star; remove it, restart, Dock shows `minimal`.
- [ ] **Step 5: Commit** (logo PNGs, icns, code, README; not the concept-sheet PNG) — "Ship the stand icon set and the app_icon setting".
