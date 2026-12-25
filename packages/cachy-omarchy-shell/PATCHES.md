# Maintained runtime patches

`PKGBUILD` lists these maintained runtime patches as `source=` entries (with
`sha256sums`) and `prepare()` applies them to the pinned source in the order of
its `_patches` array; `bin/update-upstream` therefore finds out whether they still
apply when it builds the new pin. Each patch is a unified diff (as produced by `git diff`, applied with `git apply`)
against the commit pinned by `packages/cachy-omarchy-shell/PKGBUILD:_commit`.

## Plugin watcher cleanup

Patch: `0001-stop-plugin-watcher-on-shell-exit.patch`

Reason: Quickshell leaves the `inotifywait` child alive when its Process owner exits. It also installs
no `SIGTERM` handler, so a killed shell dies at exit 143 with no QML engine teardown. Since 4.5.0
upstream stops the watcher in `Component.onDestruction` and, at the next shell start, reaps watchers
whose shell is gone; neither covers a killed shell until another one starts. The input-device watcher
added in 4.5.0 (`Commons/InputDevices.qml`) has no cleanup at all and left one `inotifywait` behind per
shell exit. The patch adds only `setpriv --pdeathsig TERM --` to the plugin watcher, so the kernel reaps it
whichever way the shell dies; 4.6 does the same for the input-device watcher itself. Runtime evidence: `tests/runtime/test_reload_watcher_reap.sh`.

Until 4.5.0 the patch also carried its own `onDestruction` handler. Next to upstream's it still applied
cleanly but made QML reject `PluginRegistry.qml`, and the shell did not start;
`tests/lib/qml_duplicates.py` (run by `tests/package/test_package_files.sh`) now catches that.

Upstream issue: not filed.

Can remove when: Quickshell/upstream guarantees child Process cleanup for a killed shell too.

## Polkit cancellation before session lock

Patch: `0002-cancel-polkit-flow-before-session-lock.patch`

Reason: An active Polkit authentication flow can leave the locked session waiting indefinitely.

Upstream issue: not filed; v1.0 acceptance evidence is in `git show v1.0.2:docs/V1_ACCEPTANCE.md` (§polkit).

Can remove when: an upstream fix is verified to cancel an active Polkit flow before the session lock becomes secure.

## Keybindings sheet on a stock CachyOS Hyprland config

Patch: `0003-adapt-menu-keybindings-to-cachy-hyprland.patch`

Reason: upstream's `omarchy-menu-keybindings` assumes an Omarchy Lua config where every bind has a
`description`. A stock CachyOS `hyprland.lua` has none, so upstream shows only two static rows. The
patch records every `hl.bind` from the Lua source (synthesizing a description from the command or
the `hl.dsp.*` expression), joins the source cache to `hyprctl binds` on modmask+key instead of
modmask+description, drops the two hardcoded Omarchy web-app rows, and changes the cache key so records from the unpatched
helper are not reused. The Lua scan itself stays upstream's (`pcall(dofile, config)` with a fake `hl`, standard libraries
not restricted; top-level code of `hyprland.lua` and `bindings.lua` runs with the user's privileges on
every cache miss, `hl.*` side effects are noops), which also follows the managed `pcall(dofile, ...)`
block into `~/.config/cachy-omarchy/hypr/bindings.lua`. A Lua row (`__lua`, `HL.Dispatcher(...)` or `function: 0x...`) is dropped only when the source
cache has no bind for its modmask+key (upstream: when it has no description). `lua` is a hard dependency:
without it the helper reports an error and exits 1 instead of showing an empty sheet. A failing scan prints
one line on stderr and its (partial) result is not cached; a menu that cannot be shown (shell not running,
`omarchy-menu-select` missing) also reports and exits 1, while Escape still exits quietly.

Upstream issue: not filed.

Can remove when: upstream's sheet lists description-less binds and joins them without a description.

## Helpers loaded before the toggles

Patch: `0004-load-helpers-before-toggles.patch`

Reason: since 4.5.0 the `window-opaque` and `window-glassy` toggles call the global `o.window`, but
`default/hypr/toggles.lua` relies on Omarchy's own `hyprland.lua` having loaded `default.hypr.helpers`.
Our `bindings.lua` requires only the toggles, and the user's copy of it is never overwritten on upgrade,
so the fix has to be in the packaged module. Covered by `tests/runtime/test_toggles_seam.sh`.

Upstream issue: not filed.

Can remove when: upstream's `toggles.lua` loads the helpers itself.

## Saved layouts converted before the default changes

Patch: `0005-convert-saved-layouts-before-default-change.patch`

Reason: up to 4.0.5 a workspace layout was saved as a plain `hl.workspace_rule`, which names no mode. With
a floating default those workspaces would float too. Upstream converts the files in
`migrations/1791698594.sh`, but this package runs no migrations. The files are only misread once a default
is saved, so `omarchy-hyprland-workspace-layout-default` converts them just before it saves one. Covered by
`tests/runtime/test_toggles_seam.sh`.

Upstream issue: none; upstream relies on its migration.

Can remove when: upgrades from 4.0.5 or older are no longer supported.

## Only generated locales offered

Patch: `0006-offer-only-generated-locales.patch`

Reason: `omarchy-locale-generate` is not staged (`tests/data/closure-exceptions.tsv`), so choosing a
language without a generated locale ran a missing command through `pkexec` and failed without a message.
`omarchy-language list`, which the menu reads, now lists only languages whose locale exists, and choosing
another one on the command line explains how to generate it (since 4.6 the generating step is in
`omarchy-locale-session`, which the patch also changes). Covered by
`tests/runtime/test_language_locales.sh`.

Upstream issue: none; upstream ships the generator.

Can remove when: this package stages a working `omarchy-locale-generate`.

## Foreign locks left alone, lock warning retried

Patch: `0007-leave-foreign-locks-and-retry-lock-warning.patch`

Reason: two gaps in `omarchy-system-sleep-lock`. When another locker such as hyprlock already held the
session, it asked the shell to lock as well; Hyprland refuses that and Quickshell dies of the protocol error
(measured on Hyprland 0.57.2, `docs/RUNTIME_STARTUP.md` §25). It now takes a session that is already locked as
done. And the warning that the machine slept unlocked waited up to 25 seconds for the shell that had just
failed to answer, then was lost; it is now bounded and handed to a transient user unit that retries, also after
resume. Covered by `tests/runtime/test_sleep_lock.sh`.

Upstream issue: not filed.

Can remove when: upstream checks for a foreign lock before asking the shell, and bounds and retries the warning.

## Stranded lock recovery without open takeover

Patch: `0009-recover-stranded-lock-without-open-takeover.patch`

Reason: a shell that dies while the session is locked leaves the lock behind, and upstream lets the next shell take
it over. Hyprland allows that only with `misc:allow_session_lock_restore`. Upstream turns it on for good in
`default/hypr/looknfeel.lua`, which this package does not load; with it off the new shell is refused and dies until
the supervisor gives up. Left on, hyprlock can take the lock from a live shell, and unlocking hyprlock then opens the
session while the shell still reports it locked, so later locks do nothing (measured, `docs/RUNTIME_STARTUP.md`
§26). `omarchy-hyprland-session-lock-stranded` now turns the option on only until the shell holds the lock, at most
about 10 seconds, and leaves an option that the user turned on alone. A marker in the runtime directory tells the
two apart, so an interrupted recovery is closed by the next one. Closing is checked and tried again, and a failed
recovery is reported in the journal. The guard also knows swaylock, gtklock and waylock now. Covered by
`tests/runtime/test_stranded_lock.sh`.

Upstream issue: not filed.

Can remove when: a refused lock no longer kills Quickshell and the shell notices when another client takes its lock.

## Default browser without the bundled extensions

Patch: `0010-set-browser-without-bundled-extensions.patch`

Reason: since 4.6 `omarchy-default-browser` calls `omarchy-install-browser-extensions` for an installed
Chromium-based browser before it sets it. That helper is not staged (it writes a root-owned Chrome policy and
the browser's flags file), so choosing Chromium, Brave or Edge exited 1 and Chrome opened an install terminal,
both without changing the default. The patch skips that step when the helper is missing, as in 4.5.0. Runtime
evidence: `tests/runtime/test_default_browser.sh`.

Upstream issue: not filed.

Can remove when: the extension helper is staged, or upstream sets the browser without it.

## App versions with slash-terminated data directories

Patch: `0011-read-app-versions-with-slashed-data-dirs.patch`

Reason: `omarchy-launch-versions` maps each path `pacman -Qo` prints back to the path it passed. With an
`XDG_DATA_DIRS` entry ending in `/` (flatpak's profile script sets `/usr/local/share/:/usr/share/`) the two differ,
the lookup is empty and the helper stops at the first app, so the app grid shows no versions. Runtime evidence:
`tests/runtime/test_launch_versions.sh`.

Upstream issue: not filed.

Can remove when: upstream normalizes the directories itself.

## Menu rows without a staged helper (staging step, not a patch)

Script: `filter-menu.py`, run at the end of `stage-upstream.sh`

Reason: about half of the upstream menu calls helpers this package does not ship (package install and removal,
boot, accounts). Those rows showed and failed. The script drops a row when its `action` names a file in upstream
`bin/` that is neither staged nor an overlay compat copy, and shows the `trigger.share.*` rows only when
`localsend` is installed. The build fails if a row no longer fits on one line. Test:
`tests/package/test_menu_filter.sh`.

Can remove when: upstream guards those rows itself.
