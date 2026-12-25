# Cachy Omarchy Overlay

*[한국어 README](README.ko-KR.md)*

An Arch package overlay that runs the [Omarchy](https://github.com/basecamp/omarchy)
Quattro shell **as upstream ships it** on CachyOS + Hyprland.

It does not reimplement the launcher. It pins the official Omarchy repository to a
specific commit, extracts and packages only the runtime it needs, and patches only
where a patch is unavoidable (SPEC §1).

```text
SUPER + SPACE  →  Omarchy Quattro launcher / menu
SUPER + K      →  Omarchy-style keybinding viewer
```

## Components

Three Arch packages are produced.

| Package | Version | Role |
|---|---|---|
| `cachy-omarchy-shell` | 4.6.2-4 | The pinned Omarchy Quattro shell runtime (Quickshell tree, `omarchy-settings` excluded) |
| `cachy-omarchy-overlay` | 1.0.2-12 | The CachyOS integration layer (wrapper commands, Hyprland bindings, defaults) |
| `cachy-omarchy-screensaver` | 1.3.1-2 | Upstream's native `omarchy-screensaver`, built from source with the CACHYOS text |

The upstream pin is managed by `upstream.lock` (currently `basecamp/omarchy @ v4.6.2`,
`ce72105`).

Three overlay setup and diagnostic commands are installed into `/usr/bin`:

- `cachy-omarchy-bindings` — inject/remove the managed source block in your Hyprland config
- `cachy-omarchy-init` — one-time user setup (never overwrites existing files)
- `cachy-omarchy-doctor` — read-only diagnostics (including theme state)

Runtime commands come from the audited upstream helper set: `omarchy-menu toggle`
opens the launcher, `omarchy-menu-keybindings` opens the keybinding viewer,
`omarchy-theme-set` applies a theme, and `omarchy-shell` sends IPC requests.
`omarchy-restart-shell` is the overlay's lock-aware restart implementation.

The menu also shares the clipboard, files or folders over LocalSend (`Trigger > Share`,
shown only when `localsend` is installed), converts pictures and videos
(`Trigger > Transcode`), and manages shell plugins (`Setup > Plugins`). A plugin added
from a git URL is third-party code that runs inside your shell.
Upstream menu rows that call a helper this package does not ship (mostly package install
and removal) are removed from the packaged menu.
The former `cachy-omarchy-shell` and `cachy-omarchy-launcher` commands have been removed;
`cachy-omarchy-shell` remains the runtime package name.

## Session requirement

Choose **Hyprland (uwsm-managed)** at login. The shell and overlay packages conflict with the official
`omarchy` package because both own `/usr/bin/omarchy-*` names.

## Themes

The upstream theme pipeline is used as-is. The first `cachy-omarchy-init` seeds
"Tokyo Night" only when no theme is present.

```bash
omarchy-theme-set "Nord"     # switch — bar and menu update without a shell restart
```

You can also use `Style > Theme` in the launcher menu. Theme state lives where upstream
puts it, `~/.local/state/omarchy/current/theme/`, and a user overlay
(`~/.config/omarchy/themes/<name>/`) is merged over the packaged themes.

## Utility plugins

Five upstream first-party plugins — clipboard, emojis, image-picker, reminders, and OSD —
are loaded by default per upstream's own rules. The helpers their QML calls and the
runtime dependencies they need (`jq`, `wl-clipboard`, `wtype`, `wireplumber`,
`pipewire-pulse`, `xdg-utils`) are packaged alongside them.

- **Clipboard** — the clipboard entry in the menu, or the `omarchy.clipboard` toggle.
  History is written to the same file upstream uses,
  `~/.local/state/omarchy/clipboard-history.json` (300 entries max, local only), and
  sensitive selections (password-manager hints and the like) are not stored.
  `cachy-omarchy-doctor` reports the path and entry count read-only. Nothing clears the
  history but an explicit user action.
- **Emojis** — the Emoji entry in the menu. Puts the chosen emoji on the clipboard and
  pastes it once into the focused application. Cancelling has no side effects.
- **Image picker** — the upstream image grid used for theme and background selection
  (`omarchy-menu-images`).
- **Reminders** — configured through `omarchy-reminder -i` or the menu. Uses only user
  systemd timers (`omarchy-reminder-*.timer`) and metadata under
  `${XDG_RUNTIME_DIR:-/tmp}/omarchy-reminders/` — no system units, no `/etc`, no root.
- **OSD** — the volume and microphone-mute helpers plus `omarchy-osd` raise the upstream
  `omarchy.osd` panel. Audited helpers are exposed as `/usr/bin/omarchy-*`; they require
  the graphical uwsm session's `OMARCHY_PATH` to run correctly. No XF86 media-key bindings are injected;
  the only reachable paths are the explicit CLI and the menu. (The screen-brightness chain
  is out of scope.)

## Weather widget

The bar weather widget and its panel send real requests to **geo.omarchy.org** (IP
city lookup), to **wttr.in** (current conditions) and to **Open-Meteo** (`api.open-meteo.com`
forecast and `geocoding-api.open-meteo.com` city search). A saved location is
written only by `omarchy-weather-location --set`, into
`~/.local/state/omarchy/settings/weather.json` (upstream default path). If that
file is absent, every lookup infers the city from the client IP via geo.omarchy.org and
does not persist it. To disable the widget, remove `omarchy.weather` from the
bar layout in `~/.config/omarchy/shell.json`. Creating that file does not
deep-merge: package defaults are ignored wholesale, and `cachy-omarchy-doctor`
WARNs on its existence (`docs/RUNTIME_STARTUP.md`).

### Support scope

**Only `hyprland.lua` configs are supported.** `hyprland.conf` is not: it
cannot run Lua, so bindings, shell autostart and the Lua toggle files would not
apply. `cachy-omarchy-bindings` and `cachy-omarchy-init` refuse a conf-only setup
before writing anything, and `cachy-omarchy-doctor` fails. This does not claim laptop-lid support: the
overlay does not stage upstream's lid-switch binding. See the "지원 계약" section in SPEC.md.

**Upgrading from a `hyprland.conf` setup.** The managed block an earlier version
put in `hyprland.conf` sources your copy `~/.config/cachy-omarchy/hypr/bindings.conf`,
so it keeps working right after the upgrade, but nothing maintains it any more
(the shipped original is gone, so `--force` cannot refresh it). Move to
`hyprland.lua`, re-run `cachy-omarchy-bindings`, then delete the block in
`hyprland.conf` and the `bindings.conf` copy yourself. `cachy-omarchy-doctor`
warns about a leftover block. The tools never edit or delete either file.

## Session lifecycle

The idle → screensaver → lock → wake chain is packaged: the idle timer launches
the screensaver, and a later timer locks the screen, which closes the
screensaver. While locked, the display and keyboard backlight turn off (`off`);
waking restores them (`restore`).
There is no laptop-lid trigger in this product — upstream's lid-switch
keybinding (`default/hypr/bindings/utilities.lua`) is never staged, so closing
the lid does not run `omarchy-hyprland-monitor-clamshell` here. That helper is
still shipped and still reachable, just transitively, through the same
`omarchy-system-wake` call the idle/lock chain already makes. Likewise, only
`omarchy-brightness-keyboard`'s `off`/`restore` subcommands are wired up;
`up`/`down`/`cycle` are upstream media-key (XF86Kbd*) bindings this overlay
does not ship.

The screensaver is its own package, `cachy-omarchy-screensaver`, which the shell
package depends on; it needs no terminal and no `ttfx`. It draws the text in
`~/.config/omarchy/branding/screensaver.txt`, or CACHYOS when that file is missing.
An installed `ttfx` is no longer used. The clamshell/toggle
seam that this chain uses only runs for `hyprland.lua` configs (see `docs/RUNTIME_STARTUP.md`).

### Lock before suspend

`omarchy-sleep-lock.service` locks the session before the machine suspends, however
the suspend was started (menu, lid, `systemctl suspend`). It is on by default and
starts at the next login after installing or upgrading. If the lock does not
complete in time (about 4 seconds with the default logind settings), the machine
still suspends and a critical notification says it was not locked. To turn it off:
`systemctl --user mask --now omarchy-sleep-lock.service`.

**Use one lock screen only.** A session that hyprlock already locked is left alone.
But if hypridle starts hyprlock at the same moment as Omarchy locks, the Omarchy shell
crashes and restarts. `cachy-omarchy-doctor` warns when hypridle is running.

The lock needs about 2 seconds after resume to be ready again. If you unlock and
suspend again within that time, the session is not locked.

`omarchy-recover-internal-monitor.service` is also on by default: if you turned the
laptop display off while docked and log in without an external display, it turns
the display back on.

## Startup model

The shell starts from **Hyprland autostart**, not from a systemd unit — the same model
upstream omarchy uses. `bindings.lua` runs the upstream `omarchy-launch-shell` on the
`hyprland.start` event (once per session); that supervisor relaunches the shell if Qt
dies (up to 5 times a minute). Restart manually with `omarchy-restart-shell`, which
refuses while the session is locked. If the shell does not answer, it goes on only when
Hyprland reports the session unlocked, and kills a shell that ignores the quit request.
A still of each screen covers the restart.

**Upgrading:** an existing `~/.config/cachy-omarchy/hypr/bindings.lua` is never overwritten
without `--force`. If `cachy-omarchy-doctor` reports that SUPER+K still runs the removed
`cachy-omarchy-keybindings`, run `cachy-omarchy-bindings --force`.

**Upgrading a customized bar from 4.0.5 or older:** 4.5.0 ignores `bar.centerAnchor` in
`~/.config/omarchy/shell.json` and centers the whole middle group instead, so the clock may
move off center. The package does not edit your file. To keep the old look, split the group
once (this keeps a backup in `shell.json.bak`):

```bash
f=~/.config/omarchy/shell.json
cp "$f" "$f.bak" && jq '
  .bar.centerAnchor as $a
  | (.bar.layout.center // []) as $c
  | ($c | map(if type == "object" then .id else . end) | index($a)) as $i
  | if $a != null and $i != null then
      .bar.layout.centerBegin = (.bar.layout.centerBegin // []) + $c[:$i]
      | .bar.layout.center = [$c[$i]]
      | .bar.layout.centerEnd = $c[$i+1:] + (.bar.layout.centerEnd // [])
    else . end
  | del(.bar.centerAnchor)' "$f.bak" >"$f"
```

## Build and install

The build reads the pinned upstream source from `build/omarchy`. Prepare it once
after a fresh clone. Building the screensaver also needs `rust` (cargo) and
`pkgconf`; its crates are downloaded during the build:

```bash
source upstream.lock
git clone "$OMARCHY_REPOSITORY" build/omarchy
git -C build/omarchy checkout --detach "$OMARCHY_COMMIT"
```

Then build, test, install and set up:

```bash
bin/build-packages           # build the three packages + audit into build/
bin/test-packages            # full suite against the build/ artifacts
bin/install-packages --install   # sudo pacman -U the current three from build/
cachy-omarchy-init           # one-time: create bindings and user state
```

Building and testing need CachyOS/Arch but no graphical session; the live Wayland
tests are skipped without one. Running the shell and validating it live need the
session described above.

After the first setup, log out and back into the uwsm-managed Hyprland session to
load the session environment and shell autostart. Then run the diagnostics; before
that login, doctor reports the missing `OMARCHY_PATH` as a failure:

```bash
cachy-omarchy-doctor         # check session, runtime and user configuration
```

`cachy-omarchy-init` also configures the lock screen the first time it runs. It
delegates to the upstream `omarchy-apply-lock` helper, which writes
`/etc/pam.d/omarchy-lock-password` and therefore asks for sudo. Without that PAM
service the shell refuses to lock and `omarchy-system-lock` exits 0 having done
nothing, so run `omarchy-apply-lock` yourself if you skip the prompt.
`cachy-omarchy-doctor` reports a missing service as a failure.

Upstream tracking:

```bash
bin/check-upstream           # check upstream for changes against the pin
bin/update-upstream          # refresh the pin + rebuild pipeline
bin/rollback                 # reinstall the newest older build/ artifact per package
```

The rollback target is the next lower version present in `build/`, which may be a build that was never installed. Running rollback again steps back further; delete unwanted artifacts from `build/` to exclude them. Rollback fails as a whole if the shell or overlay package is not installed; the screensaver is rolled back only when it is installed. Restart the shell afterwards with `omarchy-restart-shell`. If you roll back across the `omarchy-launch-shell` adoption (shell 4.0.4-6), re-run `cachy-omarchy-bindings --force` so the bindings copy matches the older package.

0.x builds also copied every artifact into `~/.local/state/cachy-omarchy/` (`validated-builds/`, `packages/`, `*.manifest`). Nothing reads that directory any more; delete it to reclaim the space.

## Development

```bash
./tests/test.sh              # full suite (each test runs in an isolated sandbox HOME)
./tests/test.sh doctor       # run a filtered subset
```

Document map:

- `SPEC.md` — the authoritative specification
- `UPSTREAM.md` — upstream pin and tracking policy
- `docs/RUNTIME_STARTUP.md` — startup, configuration, coexistence and restart contracts
- `docs/RUNTIME_DEPENDENCIES.md` — dependency policy and closure audit limits
- `docs/COMMAND_AUDIT.md` — staged, adapted and disabled helper inventory
- `packages/cachy-omarchy-shell/PATCHES.md` — maintained patches and removal conditions

Milestone design and implementation plans are kept in a private development tree and are
not part of this repository. Where public documents cite a design record, they name the
file only.

## Known gaps

Since 4.5.0 upstream takes screenshots with `omasnap`, which is only in the AUR
(`omasnap-bin`). Without it every screenshot action, and opening an image from the
clipboard history, fails; no fallback is shipped.
`cachy-omarchy-doctor` warns when it is missing. OCR, QR and screen recording do not use it.
The menu lists only languages whose locale is already generated: generate other
locales yourself (`/etc/locale.gen`, `locale-gen`), since the helper that does it is not staged.
Upstream's default dock also pins `folio`, `omacalc`, `omawrite`, `cliamp`, Game Vibes and the
coding agent; this package does not ship them, and an app that is not installed is left out of the dock.
If the shell dies while the session is locked, the next shell takes the lock over and shows
the lock screen again (`docs/RUNTIME_STARTUP.md` §26). The current pin has automated test
evidence, but no full live Wayland acceptance run yet
(see `UPSTREAM.md`). Release history is in the git tags
(`git tag`).

## License

MIT (`LICENSE`). Upstream Omarchy is MIT as well.
