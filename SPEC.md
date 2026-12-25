# Cachy Omarchy Overlay — SPEC.md

> Status: **v1.0 출하됨** (cachy-omarchy-overlay 1.0.x, cachy-omarchy-shell = 핀된 업스트림 버전)
> Version: **Spec 1.0**
> Date: 2026-08-16 (이후 개정은 git 이력)
> Target: **CachyOS + Hyprland**
> Upstream: **Omarchy Quattro**
> Packaging: **Arch Linux packages**
>
> This specification **supersedes all previous Walker-port and custom `coo-shell`
> specifications**. Existing implementation based on those designs is considered
> legacy and may be deleted.

---

# 1. Executive Summary

The project goal is no longer to reimplement the Omarchy Quattro launcher.

The new goal is:

> **Reuse the original Omarchy Quattro implementation wherever possible, package
> only the required upstream components for CachyOS, and continuously rebuild
> those packages as Omarchy evolves.**

The project will produce a CachyOS-safe subset of Omarchy instead of installing
the official `omarchy` package directly.

The primary user experience remains:

```text
SUPER + SPACE  -> Omarchy Quattro launcher / menu
SUPER + K      -> Omarchy-style keybinding UI
```

But the implementation strategy changes completely.

Old strategy:

```text
Omarchy source
    ↓
analyze QML
    ↓
reimplement / port launcher
    ↓
custom coo-shell
```

New strategy:

```text
Official Omarchy upstream
        ↓
pin exact version + commit
        ↓
extract/package required runtime
        ↓
minimal compatibility patches only if necessary
        ↓
Arch package
        ↓
install on CachyOS
```

The governing rule is:

> **Reuse upstream first. Package second. Patch only when necessary.
> Reimplement only as a last resort.**

---

# 2. Why This Rewrite Exists

Omarchy Quattro moved core Omarchy runtime files into Arch packages.

The official `omarchy` package contains, among other things:

```text
/usr/bin/omarchy-*
/usr/share/omarchy/install/
/usr/share/omarchy/migrations/
/usr/share/omarchy/themes/
/usr/share/omarchy/shell/
```

The Quickshell desktop shell — including the Quattro menu implementation — is
therefore already a packaged runtime artifact.

However, the official `omarchy` package is **not safe to install as a
launcher-only dependency on CachyOS**.

Its dependency tree includes:

```text
omarchy-settings
limine
limine-mkinitcpio-hook
limine-snapper-sync
snapper
sddm
...
```

`omarchy-settings` also installs or modifies system-wide configuration,
including files under:

```text
/etc
/usr/lib/systemd
/usr/share/uwsm
/etc/sddm.conf.d
/etc/mkinitcpio.conf.d
/etc/limine-entry-tool.d
```

Its install script intentionally overwrites several files, including:

```text
/etc/os-release
/etc/security/faillock.conf
/etc/nsswitch.conf
/etc/plymouth/plymouthd.conf
/etc/skel/.bashrc
```

That behavior is appropriate for a full Omarchy system but unacceptable for
this project.

Therefore:

```text
sudo pacman -S omarchy
```

is explicitly **not** the installation strategy.

Instead, this project creates a **CachyOS-specific package boundary around the
Omarchy Quattro runtime**.

---

# 3. Product Vision

A CachyOS user should be able to install a small set of packages:

```text
cachy-omarchy-shell
cachy-omarchy-overlay
```

and gain selected Omarchy Quattro desktop UX while keeping CachyOS itself.

Conceptually:

```text
CachyOS
├── CachyOS kernel
├── CachyOS repositories
├── existing Hyprland config
├── existing Waybar
├── existing notification daemon
├── existing login manager
│
├── cachy-omarchy-shell
│    └── upstream Omarchy Quattro runtime subset
│
└── cachy-omarchy-overlay
     ├── launch wrappers
     ├── Hyprland autostart
     ├── Hyprland bindings
     ├── compatibility environment
     └── update/build tooling
```

The project must not turn CachyOS into Omarchy.

---

# 4. Primary Goals

## 4.1 Launcher

```text
SUPER + SPACE
```

opens the original or minimally adapted Omarchy Quattro menu.

The preference order is:

1. original upstream component unchanged;
2. upstream component with environment/path adaptation;
3. small patch;
4. maintained compatibility shim;
5. reimplementation only when unavoidable.

---

## 4.2 Keybinding UI

```text
SUPER + K
```

should expose a useful keybinding dialog.

Preferred order:

1. reuse existing upstream Quattro mechanism;
2. adapt it to CachyOS Hyprland configuration;
3. reuse old project parser code if necessary;
4. custom UI only as a last resort.

---

## 4.3 Safe CachyOS Integration

The installation must not modify or replace:

```text
CachyOS identity
bootloader
kernel
initramfs policy
Plymouth
SDDM
system-wide PAM policy
system-wide NSS configuration
existing Waybar
```

Revised in v0.2.0 (M8). The desktop-surface entries — notification daemon and
lock screen — left this list. Installing cachy-omarchy is a statement that you
want what Omarchy provides, so its bar, notifications, OSD and lock come up on
upstream defaults; suppression is now the opt-out, not the default. Waybar
stays on the list, but not for the reason first written here: two bars were
assumed to be unusable together, and measurement showed otherwise. They stack
cleanly — layer-shell accumulates the exclusive zones, so the omarchy bar
anchors directly below Waybar with no overlap, and the only cost is 62px of
reserved height instead of 36 (RUNTIME_STARTUP §17.6). Waybar stays on the
list because paying for two bars is unlikely to be what the user wanted, and
that is something to detect and report rather than decide for them (§66).

What replaced "must not modify" for the surfaces that left the list is not
"may do anything". No package of ours owns a path under `/etc` or a system
unit for a competing daemon, and no command of ours stops, masks, disables or
uninstalls a running one.

Measured on this host (RUNTIME_STARTUP §17.4): the shell does not displace a
running notification daemon, and cannot. Replacing an owned D-Bus name needs
the requester to send `REPLACE_EXISTING` and the incumbent to have taken the
name with `ALLOW_REPLACEMENT`; the shell sends neither and does not even join
the queue — it watches for the name to be released and retries. Changing that
would mean patching quickshell itself, which is a dependency, not ours.

What decides the outcome is order, not eviction. mako's unit is `disabled`
with `Type=dbus`, so it exists only when a notification arrives while nobody
owns the name — it started six separate times on the measurement day. A shell
holding the name from session start means mako is never activated at all;
logging in with 0.2.0 installed measured exactly that (§17.7): the shell owns
the name, mako never started, and the registration WARN is gone.
Installing the package does none of this: install places files, and the
overlay ships no `.INSTALL` script (R08 pins that).

---

## 4.4 Repeatable Package Rebuilds

The project must support continuously rebuilding packages as upstream Omarchy
releases new versions.

The update pipeline must support:

```text
discover upstream release
        ↓
pin upstream version + commit
        ↓
update source lock
        ↓
apply local patches
        ↓
build packages
        ↓
package audit
        ↓
runtime smoke tests
        ↓
install only if tests pass
```

An upstream update must never automatically replace a working installation when
the new build or tests fail.

---

# 5. Non-Goals

The project does **not** aim to:

- install the full Omarchy distribution;
- make CachyOS identify itself as Omarchy;
- use the official `omarchy-settings` package;
- install the Omarchy boot stack;
- configure Limine;
- configure Snapper automatically;
- replace SDDM;
- replace UWSM configuration globally;
- replace PipeWire configuration;
- replace PAM / faillock policy;
- copy all Omarchy applications;
- copy all Omarchy developer tools;
- maintain a full fork of Omarchy;
- reimplement the whole Quattro shell;
- automatically accept every new upstream version.

---

# 6. Architecture Principles

## 6.1 Upstream Is the Source of Truth

Omarchy owns the implementation of Quattro.

This project should not casually fork behavior.

For upstream-derived code:

```text
basecamp/omarchy
```

is authoritative.

Our repository owns:

```text
packaging
compatibility
integration
tests
update automation
```

---

## 6.2 Pin Every Build

Never build production packages from a floating branch.

Every package must resolve to:

```text
upstream version
upstream commit SHA
local package revision
```

Example:

```text
Omarchy version: 4.0.1
Commit:          abcdef1234...
Package:         cachy-omarchy-shell 4.0.1-1
```

---

## 6.3 Keep Local Diff Small

The preferred local diff is:

```text
0 patches
```

If patches are necessary, each patch must:

- have one clear purpose;
- include a comment explaining why;
- have an associated test;
- be reviewed on every upstream bump.

---

## 6.4 Separate Upstream Runtime from Local Integration

Upstream-derived files and CachyOS-specific files must be different packages.

This allows:

```text
upstream runtime update
```

without overwriting:

```text
user integration/configuration
```

---

## 6.5 Package Ownership Must Be Explicit

Every installed system file should be owned by one of our packages.

Avoid installer scripts that copy arbitrary files into `/usr`.

Preferred:

```text
pacman owns system files
```

User configuration may live under:

```text
~/.config/cachy-omarchy/
```

---

## 6.6 User Configuration Is Not Package State

Package upgrades should not overwrite user customizations.

Defaults belong under:

```text
/usr/share/cachy-omarchy/defaults/
```

Live user configuration belongs under:

```text
~/.config/cachy-omarchy/
```

---

# 7. Package Architecture

The project builds three packages. The third, `cachy-omarchy-screensaver`, builds
upstream's native `omarchy-screensaver` from source (since the 4.6 pin); the shell
package depends on it.

## 7.1 `cachy-omarchy-shell`

### Purpose

Contains the upstream-derived Omarchy Quattro runtime required to run the shell
and menu.

This package tracks upstream Omarchy versions.

Example:

```text
cachy-omarchy-shell 4.0.0-1
cachy-omarchy-shell 4.0.1-1
cachy-omarchy-shell 4.0.1-2
```

Meaning:

```text
4.0.1   = upstream Omarchy version
-2      = our packaging revision
```

### Expected content

The exact content is determined by the dependency audit, but likely includes
some subset of:

```text
/usr/share/cachy-omarchy/upstream/shell/
/usr/share/cachy-omarchy/upstream/themes/
/usr/lib/cachy-omarchy/bin/
```

The package MUST NOT install:

```text
/etc/os-release
/etc/mkinitcpio.conf.d/*
/etc/limine-entry-tool.d/*
/etc/sddm.conf.d/*
/etc/security/*
/etc/nsswitch.conf
/etc/plymouth/*
/etc/skel/.bashrc
```

### Dependencies

Dependencies must be derived from actual runtime use.

Expected examples:

```text
quickshell
hyprland
jq
perl
```

Potential dependencies must be audited rather than blindly copied from the
official `omarchy` package.

The official `omarchy` dependency list must **not** be copied wholesale.

---

## 7.2 `cachy-omarchy-overlay`

### Purpose

Owns CachyOS-specific integration.

Expected content:

```text
/usr/bin/cachy-omarchy-bindings
/usr/bin/cachy-omarchy-init
/usr/bin/cachy-omarchy-doctor

/usr/share/cachy-omarchy/defaults/
```

It may depend on:

```text
cachy-omarchy-shell
```

It should evolve independently from the upstream version.

Example:

```text
cachy-omarchy-overlay 0.1.0-1
```

---

# 8. Why Separate Packages

A single package would mix two independent concerns:

```text
upstream Quattro source
+
our CachyOS integration
```

Splitting them gives:

```text
cachy-omarchy-shell
    ↑
changes whenever Omarchy changes

cachy-omarchy-overlay
    ↑
changes whenever our integration changes

cachy-omarchy-screensaver
    ↑
compiled program with its own upstream version
```

Benefits:

- smaller upgrade surface;
- easier rollback;
- cleaner ownership;
- easier debugging;
- fewer conflicts;
- ability to test new upstream shell builds against stable integration.

---

# 9. Filesystem Layout

## 9.1 Upstream Runtime

Preferred root:

```text
/usr/share/cachy-omarchy/upstream/
```

Example:

```text
/usr/share/cachy-omarchy/upstream/
├── shell/
├── themes/
├── default/themed/
├── bin/
├── config/
└── version
```

`themes/`, `default/themed/`, and the staged `bin/omarchy-theme-*` helpers
ship from the same pinned commit as the shell (M9). `colors.toml` and
`default/themed/*.tpl` evolve together; staging them from a different pin
would silently desync every rebase.

Avoid owning:

```text
/usr/share/omarchy
```

unless an audit proves that upstream hardcoded paths make relocation
impractical.

If relocation is impossible, prefer a compatibility symlink or wrapper before
using the original path.

Any use of:

```text
/usr/share/omarchy
```

must be an explicit architecture decision.

---

## 9.2 Project Runtime

```text
/usr/share/cachy-omarchy/
├── upstream/
├── defaults/
└── metadata/
```

## 9.3 Executables

```text
/usr/bin/cachy-omarchy-bindings
/usr/bin/cachy-omarchy-init
/usr/bin/cachy-omarchy-doctor
```

## 9.4 User Config

```text
~/.config/cachy-omarchy/
├── config.jsonc
├── commands.jsonc
├── environment
└── hypr/
    └── bindings.lua
```

## 9.5 User State

없음. 0.x 가 쓰던 `~/.local/state/cachy-omarchy/{logs,backups,update}` 는 미사용
잔재이며 어떤 코드도 읽거나 쓰지 않는다(§36). 지워도 된다.

---

# 10. Upstream Lock File

Repository must contain:

```text
upstream.lock
```

Example format:

```bash
OMARCHY_VERSION=4.0.0
OMARCHY_COMMIT=f0020448ca87329199de7cb12f2015ebc4a3e5e7
OMARCHY_CHANNEL=stable
OMARCHY_REPOSITORY=https://github.com/basecamp/omarchy.git
```

Optional:

```bash
OMARCHY_TAG=v4.0.0
OMARCHY_SOURCE_SHA256=...
```

Rules:

- production builds MUST use `OMARCHY_COMMIT`;
- tag alone is insufficient;
- updating the lock file is a reviewable change;
- package version must agree with the lock file.

---

# 11. Upstream Metadata

Create:

```text
UPSTREAM.md
```

It records:

```text
Repository
Version
Commit
Release date
Source license
Components packaged
Components intentionally excluded
Known compatibility patches
Last tested CachyOS environment
```

This document is human-readable.

`upstream.lock` is machine-readable.

---

# 12. Repository Structure

```text
cachy-omarchy-overlay/
├── SPEC.md · UPSTREAM.md · README.md (English) · README.ko-KR.md · LICENSE
├── upstream.lock                     # 핀: 버전·커밋·채널·저장소·태그
├── packages/
│   ├── cachy-omarchy-shell/          # PKGBUILD, stage-upstream.sh, *.patch, PATCHES.md
│   └── cachy-omarchy-overlay/        # PKGBUILD, stage-overlay.sh
├── overlay/                          # 우리가 쓴 통합층 — 오버레이 패키지의 원본
│   ├── bin/                          # cachy-omarchy-{shell,launcher,bindings,init,doctor}
│   ├── compat/bin/                   # 업스트림 이름의 적응 카피 (§44)
│   ├── defaults/shell.json           # 셸 패키지가 설치하는 기본 설정(업스트림과 동일 내용)
│   ├── defaults/screensaver.txt      # 스크린세이버 기본 문구(CACHYOS)
│   ├── hypr/bindings.lua             # 관리 블록이 불러오는 바인딩 정본
│   └── uwsm/10-cachy-omarchy         # 세션 환경 드롭인 (§45)
├── bin/                              # check-upstream, update-upstream, build-packages,
│                                     # test-packages, install-packages, rollback,
│                                     # bump-pkgrel, ci-resolve-install, package-names.sh
├── lib/runtime.sh                    # 테스트용 아티팩트 추출 헬퍼
├── tests/                            # test.sh 러너, lib/, data/, package/, runtime/
├── docs/                             # COMMAND_AUDIT, RUNTIME_DEPENDENCIES, RUNTIME_STARTUP
└── build/                            # 빌드 산출물·업스트림 클론 (git 무시)
```

---

# 13. Runtime Strategy

The desired runtime is the original Omarchy Quattro shell tree.

Preferred:

```text
Quickshell
    ↓
upstream shell.qml
    ↓
upstream plugin registry
    ↓
omarchy.menu
```

The project should not start by extracting `Menu.qml`.

The smallest acceptable unit is whatever upstream itself requires for the menu
to function reliably.

This may be:

```text
entire shell/ directory
```

That is acceptable.

The primary optimization target is **dependency safety**, not minimizing file
count.

---

# 14. `OMARCHY_PATH` Compatibility

Official Omarchy commands use:

```text
OMARCHY_PATH
```

to locate shell assets.

The overlay wrapper may set:

```bash
export OMARCHY_PATH=/usr/share/cachy-omarchy/upstream
```

before starting or calling the shell.

Preferred wrapper behavior:

```bash
#!/usr/bin/env bash
export OMARCHY_PATH=/usr/share/cachy-omarchy/upstream
...
```

If upstream components use `/usr/share/omarchy` as a hardcoded path, the
dependency audit must classify each occurrence.

Classification:

```text
ENV-COMPATIBLE
PATCH-REQUIRED
HELPER-REQUIRED
UNSAFE
```

---

# 15. Launcher Invocation

Desired public command:

```bash
omarchy-menu toggle
```

Expected logical behavior:

```text
ensure shell is alive
        ↓
IPC
        ↓
toggle omarchy.menu
```

The wrapper should use the same IPC model as upstream when possible.

Conceptually:

```text
qs ipc ... call shell toggle omarchy.menu ...
```

Do not reimplement IPC unless required.

---

# 16. Shell Process

The shell is expected to be long-lived.

Preferred lifecycle:

```text
Hyprland session starts (hyprland.start event fires once)
        ↓
omarchy-launch-shell  (launched via overlay/hypr/bindings.lua)
        ↓
Quickshell loads upstream shell tree (inherits Hyprland WAYLAND_DISPLAY)
        ↓
launcher hotkeys send IPC
```

Benefits:

- fast launcher;
- warm app index;
- matches upstream omarchy's launch model (shell/README.md 193–198);
- no startup race: the compositor environment is already correct when the
  shell launches, so the socket-wait workaround is unnecessary.

---

# 17. Shell Autostart

The shell is launched by Hyprland autostart, not a systemd user unit:

```text
/usr/share/cachy-omarchy/hypr/bindings.lua   (autostart: hl.on("hyprland.start", …))
/usr/bin/omarchy-launch-shell                (upstream, verbatim: supervises quickshell,
                                             relaunches if Qt dies, up to 5 times a minute)
```

`omarchy-launch-shell` is foreground (Hyprland `exec` forks it). `omarchy-restart-shell`
refuses while the session is locked, stops the running shell
with `quickshell kill` (a clean exit, so the supervisor does not double-start it) and
relaunches through Hyprland. IPC is the upstream `omarchy-shell`.

## User units

The shell itself never runs from a unit. Session helpers that do not draw on the
display may use the verbatim upstream user unit instead of a reimplementation. The
package enables a unit by shipping the `.wants` link its `WantedBy=` names; it never
writes to the user's home and ships no system unit. The list is closed, and
`tests/package/test_user_units.sh` enforces it:

| Unit | Why it is on by default |
| --- | --- |
| `omarchy-sleep-lock.service` | Locks the session before suspend. Without it the machine wakes up unlocked. |
| `omarchy-recover-internal-monitor.service` | Clears the "Laptop Display Off" toggle before login when no external display is connected. Without it the session can start with no visible display. |

A user turns one off with `systemctl --user mask <unit>`. logind's inhibitor window
stays at the system default: upstream raises it to 15 seconds with a system-wide
drop-in, which this package does not ship.

Migration from the former systemd unit requires
`cachy-omarchy-bindings --force` to refresh the live bindings copy. The same applies
when upgrading from a release whose bindings copy runs the removed
`cachy-omarchy-keybindings` (SUPER+K is now the patched upstream
`omarchy-menu-keybindings`); `cachy-omarchy-doctor` reports that copy as FAIL.

The overlay must not:

- start a second Hyprland;
- stop, mask, disable or uninstall a running Waybar, notification daemon or
  lock helper — detect and report, never evict (revised in v0.2.0;
  Waybar coexistence was measured on 2026-08-17, RUNTIME_STARTUP §17.6 in tag v1.0.2);
- keep upstream plugins suppressed by default. Since v0.2.0 the staged
  `shell.json` is the pinned upstream file verbatim, so bar, notifications,
  OSD, idle and lock come up enabled. Suppression is added back only where a
  live conflict has been measured, and the user opts out per surface
  (`~/.local/state/omarchy/toggles/bar-off` for the bar).

---

# 18. Plugin Policy

The upstream shell may contain many first-party plugins.

Each plugin must be classified:

```text
ENABLE
AVAILABLE
DISABLE
UNSUPPORTED
```

v0.1 target:

```text
omarchy.menu       ENABLE
keybindings UI     ENABLE or ADAPT
```

This was written for v0.1, which shipped a `shell.json` with an empty
`bar.layout` and eleven entries in `disabledPlugins`. v0.2.0 reversed that:

```text
bar                UPSTREAM DEFAULT  (user opts out via the bar-off toggle)
notifications      UPSTREAM DEFAULT  (wins the D-Bus name if it starts first;
                                     yields if mako already holds it — §17.4)
lock               UPSTREAM DEFAULT
OSD                UPSTREAM DEFAULT
```

The staged defaults file carries no `disabledPlugins` key at all, and
`tests/runtime/test_shell_config.sh` diffs it against the pinned upstream
commit so it cannot drift back silently.

The dependency audit must determine whether disabled plugins can remain
packaged but inactive.

Do not delete upstream files just because a plugin is disabled unless doing so
reduces a real dependency or conflict.

---

# 19. Hyprland Integration

Initial bindings:

```text
SUPER + SPACE -> omarchy-menu toggle (upstream)
SUPER + K     -> omarchy-menu-keybindings (upstream helper, patched: shell package patch 0003)
```

The project must not overwrite the full Hyprland config.

Only Lua configs (`~/.config/hypr/hyprland.lua`) are supported (§76). A helper
installs a managed block:

```lua
-- >>> cachy-omarchy >>>
pcall(dofile, "/home/<user>/.config/cachy-omarchy/hypr/bindings.lua")
-- <<< cachy-omarchy <<<
```

The path is absolute (`dofile` does not expand `~`, and `pcall` would swallow
the failure), with `"` and `\` escaped.

Conflict detection is mandatory.

---

# 20. Conflict Policy

If existing config already binds:

```text
SUPER + SPACE
SUPER + K
```

default behavior:

```text
detect
warn
do not silently override
```

An explicit command may replace the binding.

Example:

```bash
cachy-omarchy-doctor --bindings
```

or:

```bash
cachy-omarchy-configure --force-bindings
```

---

# 21. Official `omarchy` Package Policy

The project MUST NOT depend on:

```text
omarchy
omarchy-settings
```

The project may depend on:

```text
omarchy-keyring
```

only if a concrete need exists.

Prefer official Arch/CachyOS packages for generic dependencies.

The official Omarchy repository should not be added to the user's global
pacman configuration merely to install this project unless the user explicitly
chooses that mode in the future.

---

# 22. Package Source Policy

`cachy-omarchy-shell` should build directly from the pinned upstream Git commit.

Conceptual PKGBUILD:

```bash
pkgname=cachy-omarchy-shell
pkgver=4.0.0
pkgrel=1

_commit=f0020448ca87329199de7cb12f2015ebc4a3e5e7

source=(
  "omarchy::git+https://github.com/basecamp/omarchy.git#commit=${_commit}"
)

package() {
  cd "$srcdir/omarchy"

  install -d "$pkgdir/usr/share/cachy-omarchy/upstream"

  cp -a shell     "$pkgdir/usr/share/cachy-omarchy/upstream/"
}
```

This example is illustrative.

The real PKGBUILD must be based on the runtime dependency audit.

---

# 23. Patch Policy

Patches live next to the PKGBUILD, as makepkg `source=` entries with sha256sums:

```text
packages/cachy-omarchy-shell/*.patch
```

Naming:

```text
0001-disable-conflicting-default-services.patch
0002-relocatable-omarchy-path.patch
```

Every patch must include metadata in:

```text
packages/cachy-omarchy-shell/PATCHES.md
```

Example:

```text
Patch:
0002-relocatable-omarchy-path.patch

Reason:
Upstream assumes /usr/share/omarchy for this component.

Upstream issue:
<optional>

Can remove when:
Upstream accepts OMARCHY_PATH for this location.

Tests:
tests/runtime/path-relocation.sh
```

---

# 24. Patch Budget

The project should track:

```text
PATCH_COUNT
PATCH_LINES_CHANGED
```

Goal:

```text
PATCH_COUNT as low as possible
```

If patch count continuously grows, stop and reassess architecture.

A patch that imports large parts of a custom replacement shell is a design
smell.

---

# 25. Build Pipeline

Public command:

```bash
./bin/build-packages
```

Pipeline:

```text
load upstream.lock
        ↓
validate version/commit
        ↓
fetch source
        ↓
apply patches
        ↓
build cachy-omarchy-shell
        ↓
build cachy-omarchy-overlay
        ↓
package audit
        ↓
store artifacts in build/
```

Output:

```text
build/
├── cachy-omarchy-shell-4.0.0-1-any.pkg.tar.zst
└── cachy-omarchy-overlay-0.1.0-1-any.pkg.tar.zst
```

---

# 26. Clean Build Requirement

Production/release builds should run in an isolated Arch-compatible build
environment.

Preferred progression:

## v0.1

```text
makepkg
```

supported for local development.

## release quality

Use a clean chroot / containerized Arch package build environment.

이 요구는 CI 의 `cachyos` 컨테이너 lane 이 충족한다(깨끗한 빌드 환경).
`bin/ci-resolve-install` 은 depends 해석만 검증한다. 로컬 `bin/build-packages`
는 호스트 makepkg 이며 chroot 를 쓰지 않는다.

Reason:

- prevents accidental host dependency leakage;
- makes dependency declarations trustworthy;
- makes builds reproducible.

The exact tool may be selected during implementation based on the current Arch
toolchain.

---

# 27. Package Audit

Before installation, every built package must pass a file audit.

`cachy-omarchy-shell` is forbidden from owning paths such as:

```text
/etc/os-release
/etc/security/
/etc/nsswitch.conf
/etc/plymouth/
/etc/mkinitcpio.conf.d/
/etc/limine-entry-tool.d/
/etc/sddm.conf.d/
/boot/
/efi/
```

The test should fail the build if forbidden files appear.

Example conceptual check:

```bash
bsdtar -tf package.pkg.tar.zst
```

then compare against forbidden path rules.

---

# 28. Runtime Dependency Audit

Before Milestone 1 implementation, create:

```text
docs/RUNTIME_DEPENDENCIES.md
```

For every required upstream executable or service:

```text
name
where referenced
package providing it
required/optional
CachyOS availability
can disable?
fallback?
```

Example:

```text
quickshell
  Required: yes
  Purpose: shell runtime
  Provider: Arch/CachyOS package

hyprctl
  Required: yes
  Purpose: compositor integration

gum
  Required: unknown
  Purpose: referenced by helper scripts only?
  Decision: audit before adding dependency
```

Do not infer dependency just because official `omarchy` depends on it.

---

# 29. Upstream Update Model

Updates are not ordinary source pulls.

They are controlled packaging events.

Public commands:

```bash
./bin/check-upstream
./bin/update-upstream
```

---

# 30. `check-upstream`

Purpose:

Determine whether a newer compatible upstream Omarchy release exists.

Output example:

```text
Current:
  Omarchy 4.0.0
  f0020448...

Available:
  Omarchy 4.0.1
  abcdef12...

Status:
  update available
```

This command must not modify files.

---

# 31. `update-upstream`

Purpose:

Prepare an update branch/change locally.

Conceptual pipeline:

```text
discover new version
        ↓
resolve exact commit
        ↓
update upstream.lock
        ↓
update PKGBUILD pkgver/_commit
        ↓
reset pkgrel=1
        ↓
attempt patches
        ↓
build
        ↓
audit
        ↓
test
```

The patches are applied by the PKGBUILD's `prepare()` during the build, so one
run is enough.

If any stage fails:

```text
DO NOT INSTALL
DO NOT MODIFY CURRENT PACKAGE
```

The tracked files (`upstream.lock`, the shell PKGBUILD, both READMEs) are
restored from git, the new shell artifact is removed, the `build/` artifacts
the run overwrote are put back from a backup, and `build/omarchy` returns to
the old pin (or is removed if the run created it). `--keep` leaves the failed
state in place. Uncommitted edits elsewhere (for example under `overlay/`)
are not guarded: they go into the build and the test run, and the overlay
artifact is rebuilt under its existing name, from where the backup restores it.
Re-tagging the pinned version to another commit bumps `pkgrel`, so the new
shell never reuses the old file name.

---

# 32. Update State Machine

```text
CURRENT WORKING VERSION
          │
          ▼
NEW UPSTREAM FOUND
          │
          ▼
SOURCE PINNED
          │
          ▼
PATCH APPLY
     ┌────┴────┐
     │ fail    │
     ▼         ▼
  ABORT      BUILD
               │
          ┌────┴────┐
          │ fail    │
          ▼         ▼
       ABORT      AUDIT
                    │
               ┌────┴────┐
               │ fail    │
               ▼         ▼
            ABORT       TEST
                          │
                     ┌────┴────┐
                     │ fail    │
                     ▼         ▼
                  ABORT      READY
                               │
                               ▼
                         OPTIONAL INSTALL
```

---

# 33. Never Auto-Install a Broken Update

`cachy-omarchy-update` must separate:

```text
build
```

from:

```text
install
```

Safe default:

```bash
cachy-omarchy-update
```

means:

```text
check + build + test
```

Installation should require:

```bash
cachy-omarchy-update --install
```

or a separate command.

---

# 34. Versioning

## `cachy-omarchy-shell`

Track upstream:

```text
pkgver = Omarchy version
pkgrel = packaging revision
```

Examples:

```text
4.0.0-1
4.0.0-2
4.0.1-1
```

## `cachy-omarchy-overlay`

Independent semantic version:

```text
0.1.0-1
0.2.0-1
```

---

# 35. Optional `-git` Package

보류. HEAD 를 따라가는 `cachy-omarchy-shell-git` 은 만들지 않았다. 만든다면 안정
패키지와 conflicts 하고, 자동 설치되지 않으며, 실험용으로 표시해야 한다.

---

# 36. Rollback

`bin/build-packages` 는 결과를 `build/` 에 버전별 파일 이름으로 남기고 지우지
않는다. 그 파일들이 rollback 원천이다.

```bash
./bin/rollback
```

패키지마다 `pacman -Q` 로 설치 버전을 읽고, `build/` 에서 그보다 낮은 가장 새
버전을 `vercmp` 로 골라 `pacman -U` 한다. 더 낮은 버전이 없는 패키지는 그대로
둔다(overlay 는 독립 버전이라 흔하다). 둘 다 없으면 아무것도 하지 않고 실패한다.
대상은 `build/` 에 있는 바로 아래 버전이며, 한 번도 설치한 적 없는 빌드일 수
있다. 다시 실행하면 한 단계씩 더 내려간다. 원치 않는 버전은 `build/` 에서 그
아티팩트를 지워 후보에서 뺀다.
`COO_ROLLBACK_SMOKE_BIN` 을 주면 pacman 뒤에 실행하며, 실패하면 다운그레이드는
이미 끝났다는 오류로 종료한다. 셸이나 overlay 패키지가 설치돼 있지 않으면
rollback 전체가 실패한다. 스크린세이버는 설치돼 있을 때만 되돌린다. rollback 뒤에는 `omarchy-restart-shell` 로
셸을 다시 시작한다.

Rollback must not restore unrelated CachyOS system files.

0.x 의 `~/.local/state/cachy-omarchy/{validated-builds,packages}` 와
`*.manifest` 는 더 이상 쓰지도 읽지도 않는다. 지워도 된다.

---

# 37. Installation

Initial developer installation:

```bash
./bin/build-packages
./bin/test-packages
./bin/install-packages --install
```

`install-packages --install` 은 `build/` 의 현재 버전 세 파일로 아래 명령을 실행한다:

```bash
sudo pacman -U build/cachy-omarchy-screensaver-<ver>-<rel>-x86_64.pkg.tar.zst build/cachy-omarchy-shell-<ver>-<rel>-any.pkg.tar.zst build/cachy-omarchy-overlay-<ver>-<rel>-any.pkg.tar.zst
```

No install script should blindly copy files into `/usr`.

---

# 38. User Configuration Initialization

On first use, if:

```text
~/.config/cachy-omarchy/
```

does not exist, copy project defaults.

Do this with a user-level helper, not a package post-install script that assumes
a particular user.

Example:

```bash
cachy-omarchy-init
```

Since v0.3.0 (M9) init also seeds the default theme: if
`~/.local/state/omarchy/current/theme.name` is absent *or empty* (the same
`[[ ! -s ]]` test upstream's `install/user/theme.sh` uses), it applies
"Tokyo Night" via `omarchy-theme-set` — headless (symlink only) when
no shell is running, through the live path otherwise. An existing theme is
never overwritten (§6.6).

---

# 39. Runtime Commands

Minimum commands:

```text
cachy-omarchy-bindings
cachy-omarchy-init
cachy-omarchy-doctor
```

Developer/update commands remain in the source repository initially.

---

# 40. Doctor

`cachy-omarchy-doctor` should check:

```text
CachyOS / Arch-family
Hyprland
Quickshell
cachy-omarchy-shell package
cachy-omarchy-overlay package
OMARCHY_PATH compatibility root
shell.qml
Quickshell process
IPC ping
omarchy.menu availability
launcher invocation
Hyprland binding conflict
keybinding invocation
```

It should also report installed package versions:

```text
Upstream Omarchy runtime: 4.6.2-4
Overlay integration:      1.0.2-12
```

---

# 41. Logging

Runtime logs:

```text
journalctl --user -t omarchy-shell
```

사용자 로그 디렉터리는 없다(§9.5).

Do not log:

- clipboard contents;
- launcher query text by default;
- environment secrets.

---

# 42. Security Requirements

## 42.1 Source

Production builds use a pinned commit.

Never:

```bash
curl URL | sh
```

## 42.2 Packages

Package audit must verify forbidden paths.

## 42.3 Commands

Do not execute upstream Omarchy commands that assume a full Omarchy system
unless audited.

Every exposed command should be classified:

```text
SAFE
ADAPTED
DISABLED
```

## 42.4 Privilege

The shell runs as the user.

No Quickshell plugin gets root access.

Package installation uses pacman normally.

---

# 43. Upstream Helper Command Audit

Quattro shell/menu actions may invoke:

```text
omarchy-*
```

helpers.

Create:

```text
docs/COMMAND_AUDIT.md
```

For each referenced helper:

```text
command
called from
purpose
dependencies
safe on CachyOS?
package/copy/wrapper/disable
```

Example classification:

```text
omarchy-shell
  ADOPT
  Stage the upstream IPC client verbatim.
  The uwsm session supplies OMARCHY_PATH; no cachy-omarchy-shell command is installed.

omarchy-theme-set
  ADOPT (M9 — was "DISABLE initially" at M2)
  Run upstream verbatim through `/usr/bin/omarchy-theme-set`; the uwsm
  session supplies OMARCHY_PATH and no layer alters PATH. Theme runtime
  ships from the same pin (§9.1).
```

---

# 44. Compatibility Shim Policy

Compatibility adapters are used only where CachyOS requires actual behavioral
changes. Their executable bodies remain under `/usr/lib/cachy-omarchy/compat/bin`,
with `/usr/bin` containing relative symlinks only.

Classification rule:

```text
environment difference only  → use the upstream command as-is (/usr/bin)
actual behavioural difference → cachy-omarchy-* adapter
```

---

# 45. Session Environment

The graphical Omarchy session provides the upstream Omarchy runtime environment.

- `OMARCHY_PATH` is supplied by the uwsm session environment
  (`/usr/share/uwsm/env-hyprland.d/10-cachy-omarchy`). It exists only inside
  the graphical session; it does not propagate to TTY or SSH.
- `PATH` is never manipulated at any layer.
- Audited, staged upstream helpers are exposed globally as `/usr/bin/omarchy-*`.
  The names resolve system-wide, but outside the graphical session they do not
  work because `OMARCHY_PATH` is absent. This is intended.
- Nothing is installed under `/etc` (P01 forbidden paths).

The session manager is uwsm (`hyprland-uwsm.desktop`, shipped by the Arch
`hyprland` package). Shell startup stays on the Hyprland `hyprland.start`
autostart; it is not moved back to a systemd unit.

---

# 46. Testing Layers

Testing is divided into four layers.

## 46.1 Package Tests

No graphical session required.

Test:

- package files;
- forbidden paths;
- declared dependencies;
- version metadata;
- lock consistency;
- patch application;
- reproducible source pin.

## 46.2 Static Runtime Tests

Inspect upstream/runtime tree.

Test:

- expected shell entry exists;
- expected plugin exists;
- no missing project wrapper;
- configuration paths resolve.

## 46.3 Shell Smoke Tests

Inside a Hyprland/Wayland session:

```text
shell starts
IPC responds
menu plugin exists
menu can open
menu can close
```

## 46.4 Integration Tests

Manual or automated environment:

```text
SUPER + SPACE
SUPER + K
application launch
shell restart
package upgrade
package downgrade
```

---

# 47. Required Package Tests

At minimum:

```text
P01 forbidden /etc paths absent
P02 omarchy-settings not dependency
P03 limine not dependency
P04 sddm not dependency
P05 shell.qml packaged
P06 omarchy.menu packaged
P07 upstream commit matches lock
P08 pkgver matches lock
P09 patch set applies cleanly
P10 package can be removed cleanly
```

---

# 48. Required Runtime Tests

At minimum:

```text
R01 shell process starts
R02 shell IPC ping succeeds
R03 menu plugin is discoverable
R04 launcher toggles
R05 Escape closes launcher
R06 application can be launched
R07 omarchy-restart-shell recovers
R08 absence of Waybar modification
R09 no notification daemon is stopped, masked or uninstalled by us
R10 no lock helper is stopped, masked or uninstalled by us
```

R09 and R10 were reworded in v0.2.0. They used to read "absence of ...
replacement", which the packaged defaults satisfied by disabling the upstream
plugins outright. That suppression is gone: the shell now ships the
notification and lock plugins enabled. What survives, and what these criteria
measure, is that we never own a `/etc` path or system unit for a competing
daemon and never stop one — `tests/runtime/test_runtime_reliability.sh` audits
both directions.

Measured (RUNTIME_STARTUP §17.4): with mako already holding
`org.freedesktop.Notifications`, the shell could not register it, did not join
the queue, and backed off. R09 holds here for a stronger reason than restraint
— the shell has no mechanism to take an owned name. Where the shell starts
first, it simply owns the name and mako, whose unit is disabled and D-Bus
activated, is never started — measured on a fresh login in §17.7; that is
still ordering, not eviction.

---

# 49. Required Update Tests

```text
U01 no-update exits cleanly
U02 new version updates lock
U03 pkgrel resets on pkgver update
U04 local revision can bump pkgrel
U05 patch failure blocks install
U06 build failure blocks install
U07 audit failure blocks install
U08 runtime failure blocks install
U09 previous package remains installable
U10 rollback works
```

---

# 50. Legacy Architecture Retirement

완료. 옛 Walker 포트·자체 `coo-shell` 코드는 모두 지웠다. 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 51. Legacy Code That May Be Reused

완료(§50). 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 52. Migration Rule

A previous implementation feature should be retained only if:

```text
it solves a requirement in this SPEC
AND
it is simpler than using upstream
AND
it does not increase maintenance burden
```

Otherwise remove it.

---

# 53. Milestone 0 — Official Package Audit

완료. 목표·완료 기준의 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 54. Milestone 1 — Minimal `cachy-omarchy-shell` Package

완료. 목표·완료 기준의 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 55. Milestone 2 — Launch Original Quattro Shell

완료. 목표·완료 기준의 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 56. Milestone 3 — Original Quattro Launcher

완료. 목표·완료 기준의 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 57. Milestone 4 — Keybinding UI

완료. 목표·완료 기준의 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 58. Milestone 5 — Overlay Package

완료. 목표·완료 기준의 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 59. Milestone 6 — Update/Rebuild Pipeline

완료. 목표·완료 기준의 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 60. Milestone 7 — Reliability

완료. 목표·완료 기준의 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# Milestone 9 — Theme Runtime

*(번호 없는 절 — §61 이하의 기존 번호를 유지한다. M8 도 같은 방식으로
기존 절에 개정 주석으로 녹였다.)*

Adopt the upstream theme pipeline instead of reimplementing it. The decision
record lives in the private development tree
(`2026-08-17-m9-theme-runtime-design.md`, D1–D8); in short:

- `themes/`, `default/themed/`, and the theme helper tier ship from the same
  pinned commit as the shell — `colors.toml` and `*.tpl` are one co-evolving
  pair (§9.1).
- Theme application is upstream `omarchy-theme-set` run verbatim through the
  `/usr/bin/omarchy-theme-set`, with OMARCHY_PATH supplied by the uwsm session (§45).
- Theme state stays at `~/.local/state/omarchy/current/theme/` — the paths
  Quattro's `shell/Commons/Color.qml` already reads. No relocation.
- The first-run default is "Tokyo Night", seeded by `cachy-omarchy-init`
  only when no theme exists yet (§38).
- Tier C helpers are not staged: `omarchy-plymouth-set-by-theme`
  (writes /etc), `omarchy-theme-set-browser` (writes /etc policies),
  `omarchy-theme-set-keyboard*` (hardware-specific). Because
  `omarchy-theme-set` unconditionally calls the browser/keyboard hooks by
  name, both ship as no-op compat shims (`compat/bin/`, §44) — without them
  every theme switch leaks "command not found" to stderr while exiting 0.
  Menu rows whose action calls an upstream helper that is not staged are removed
  from the packaged `omarchy-menu.jsonc` at staging time (`filter-menu.py`);
  submenus left empty are hidden by the shell. LocalSend share rows are shown
  only when `localsend` is installed.
- `omarchy-theme-install`/`-update`/`-remove` were Tier C ("network installs")
  but are staged as of 0.8.0: the audit read of the upstream scripts showed
  they are self-contained (`git clone`/`git pull`/`rm -rf ~/.config/omarchy/themes`
  + the already-staged `omarchy-theme-set`) with no channel/pkg/`omarchy-settings`
  dependency. The 0.8.0 verbatim expansion (`docs/COMMAND_AUDIT.md`) reclaimed
  them alongside 52 other helpers the "full Omarchy OS" assumption had
  mis-classified as DISABLED.

The shell-side palette requires no code change: Color.qml watches
`current/theme/colors.toml` and `shell.toml`, and the generated
`hyprland.lua` reaches Hyprland through the managed source block (guarded
load in `bindings.lua`).

---

# Milestone 10 — Utility Plugin Runtime

*(번호 없는 절 — M8·M9 와 같은 방식.)*

Close the helper and dependency contract for the five first-party utility
plugins that upstream default-enables (`omarchy.clipboard`, `omarchy.emojis`,
`omarchy.image-picker`, `omarchy.reminders`, `omarchy.osd`). The decision
record lives in the private development tree
(`2026-08-17-m10-utility-plugins-design.md`, D1–D7, P01–P10); in short:

- These plugins are already loaded — `plugins: []` plus absent
  `disabledPlugins` means first-party non-bar plugins default-enable
  (upstream rule). M10 stages no plugin toggle and patches no QML; it stages
  the verbatim helper closures the QML already calls.
- Clipboard history is upstream local state only:
  `$HOME/.local/state/omarchy/clipboard-history.json` (HOME-fixed, not
  XDG_STATE_HOME — Clipboard.qml:20) plus hashed image files, capped at 300
  entries, with sensitive selections never persisted. `cachy-omarchy-doctor`
  discloses path and entry count read-only; clearing remains the user's
  explicit action (§66).
- Typing/paste (`wtype`) happens only after an explicit overlay selection.
  The upstream paste helpers swallow `wtype` failures (`|| true`); under D1
  that is a declared exception — P08 governs missing dependencies and helper
  closures (`command not found`), not this upstream behavior.
- Reminders use `systemd-run --user` timers named `omarchy-reminder-*` with
  metadata in `${XDG_RUNTIME_DIR:-/tmp}/omarchy-reminders/` — runtime dir,
  not state dir, and verbatim so it stays that way. No system units, /etc,
  or root.
- OSD adoption is the direct `omarchy-osd` IPC plus the volume/mic-mute
  audio bridge (`pactl`/`wpctl`). M10 left `omarchy-audio-output-switch` and
  the display-brightness chain unstaged because they pull pipewire user
  config and hardware tools; a later verbatim expansion staged both (see the
  following section). The mic-mute LED helper
  (`omarchy-brightness-keyboard-mute`) is a guarded no-op without
  `/sys/class/leds/platform::micmute` and ships verbatim.
  No XF86 media key is injected into the managed bindings — audio helpers
  are reachable only via explicit CLI/menu paths until a future milestone
  audits real user binds and gets approval.

---

# Helper expansion — audio switch, display brightness, input guards

*(번호 없는 절 — M8–M10 과 같은 방식.)*

Stage the remaining verbatim closures that M10 classified as Tier C, plus the
menu `when` guards for touchpad and touchscreen. No wrappers.

*v0.9 rebaseline:* the paragraph originally here excluded `omarchy-hw-laptop`
and the `omarchy-hyprland-monitor-internal(-mirror)` chain, reasoning that
CachyOS Hyprland configs do not source `~/.local/state/omarchy/toggles/hypr/`
and that staging the laptop guard would unhide menu rows whose actions
cannot persist. That judgment was reversed: both are staged
(`stage-upstream.sh:185,186,226`) — see `UPSTREAM.md` "Components
intentionally excluded" and `docs/RUNTIME_DEPENDENCIES.md`.

- Audio: `omarchy-audio-output-switch` plus
  `omarchy-audio-output-set-default`, `omarchy-audio-tuning`,
  `omarchy-hw-match`, and `omarchy-restart-audio`. Matching templates live
  under `$OMARCHY_PATH/default/audio/` and
  `default/systemd/user/omarchy-speaker-tuning.service`. The package does
  not write `~/.config/pipewire` or enable this unit; `omarchy-audio-tuning
  on` copies those templates. The user units the package does enable are
  listed in §17; the remaining upstream units (`omarchy-crash-watch` and
  friends) stay unstaged.
- Brightness: `omarchy-brightness-display{,-ddc,-apple}`, `omarchy-hw-display`,
  `omarchy-hyprland-monitor-focused{,-apple}`. The bar's `omarchy-monitor-state`
  already calls this chain. `brightnessctl`, `ddcutil`, and `lsp-plugins-lv2`
  are optdepends — missing tools fail that path; they are not hard depends.
- Input: `omarchy-hw-touchpad`/`-touchscreen` plus
  `omarchy-toggle-touchpad`/`-touchscreen`/`-input-device`. The immediate
  toggle is `hyprctl eval`. Persistence via the hypr toggles lua directory
  is best-effort on CachyOS.
- XF86 media keys remain uninjected (M10 D6).

---

# 61. v0.1 Acceptance Criteria

All must be true:

- [x] Runs on CachyOS.
- [x] Omarchy OS is not installed.
- [x] Official `omarchy` package is not required.
- [x] Official `omarchy-settings` package is not required.
- [x] Quickshell is used.
- [x] Upstream Quattro shell source is reused.
- [x] Upstream source is pinned to a commit.
- [x] `cachy-omarchy-shell` builds successfully.
- [x] Package owns no forbidden system paths.
- [x] Long-running shell starts as user.
- [x] IPC works.
- [x] `SUPER + SPACE` opens Quattro launcher.
- [x] Normal applications can launch.
- [x] `SUPER + K` opens keybinding UI.
- [x] Existing Hyprland config is preserved.
- [x] An installed Waybar is not removed or stopped by us.
- [x] A running notification daemon is not stopped, masked or uninstalled by us.
- [x] An installed lock helper is not removed or stopped by us.
- [x] Rebuild against a newer upstream release is automated.
- [x] Failed updates do not install.
- [x] Previous working package can be rolled back.

전 항목 측정됨(v1.0 기준). 항목별 증거 원장과 실측 기록은 태그 `v1.0.2` 의
`docs/RC_GAP_INVENTORY.md`·`docs/V1_ACCEPTANCE.md`·`docs/RUNTIME_STARTUP.md` §12–§22 에 있다.

잠금 공존 실측(`docs/RUNTIME_STARTUP.md` §22, §26)이 남긴 결정: ext-session-lock 은 클라이언트 하나만
쥐고, 거부당하면 quickshell 은 프로토콜 오류로 죽는다. 셸이 잠근 채 죽으면 새 셸이 그 잠금을 이어받는다.
다른 quickshell 이나 알려진 잠금 프로그램이 살아 있으면 이어받지 않으며, Hyprland 의 `misc:allow_session_lock_restore` 는
이어받는 동안만 켠다(패치 0009, `tests/runtime/test_stranded_lock.sh`). 상시로 켜지 않는다.

---

# 62. Update UX

보류. 사용자용 `cachy-omarchy-update` 는 만들지 않았다. 업데이트는 저장소의
`bin/check-upstream` → `bin/update-upstream` → `bin/install-packages` 로 한다(§29–§33).

---

# 63. CI / Automation

`.github/workflows/ci.yml` 이 push·PR 마다 CachyOS 컨테이너에서 두 lane 을 돈다:

- **tests** — 핀 커밋으로 세 패키지를 빌드하고 `bin/test-packages` 로 전체 스위트를
  돌린다. 허용목록 밖의 `skip:` 은 실패다.
- **resolve** — tests lane 이 올린 아티팩트를 받아(다시 빌드하지 않는다), 로컬 pacman
  저장소로 실제 설치 트랜잭션을 돌려 의존 선언이 충분한지 증명하고, headless `cachy-omarchy-init` 과 폐쇄 스캐너를 설치 트리에 돌린다.

CI 는 릴리스를 발행하지 않는다. 업스트림 새 릴리스 감지·PR 자동화는 없다.

---

# 64. Future Local Repository

보류. 배포는 로컬 `.pkg.tar.zst` 다. pacman 저장소는 패키지 경계가 안정되고
서명(§65)이 갖춰진 뒤에만 검토한다.

---

# 65. Signing

보류. 공개 저장소를 만든다면 자체 서명 키, 문서화된 신뢰 부트스트랩, 서명된
DB·패키지가 필요하다. 업스트림 Omarchy 저장소의 신뢰 설정을 그대로 복사하지 않는다.

---

# 66. Failure Philosophy

The project must prefer:

```text
do nothing
```

over:

```text
break the desktop
```

If uncertain:

- do not install;
- do not overwrite;
- leave previous package in place;
- print actionable diagnostics.

Adopting upstream defaults in v0.2.0 did not weaken this. Coming up on
upstream defaults is a decision about what our own shell draws; it is not a
licence to reach into somebody else's daemon. The rule for a competing
surface is detect, report, and let the user decide:

- no command of ours stops, masks, disables or uninstalls a running daemon —
  not `init`, not `doctor`, not any install script;
- user state is never deleted to change a default. A `bar-off` toggle written
  by 0.1.x survives the upgrade; `doctor` prints the one-line `rm` and stops
  there;
- where a takeover looks inherent to the mechanism, measure it before writing
  it down as fact. "Starting the shell reclaims mako's D-Bus name within a
  second" did not survive measurement (RUNTIME_STARTUP §17.4) — the shell
  cannot take an owned name at all. What it can do is hold the name first, so
  the on-demand daemon is never activated. Either way it must stay reversible
  by not starting the shell.

---

# 67. Development Rules for Coding Agents

Any AI/code agent implementing this specification MUST:

1. Read the entire SPEC.
2. Treat all earlier Walker/custom-shell specs as obsolete.
3. (Milestones 0–10 are complete; see §53–§60.)
4. Do not reimplement the launcher before proving upstream cannot be reused.
5. Never add `omarchy-settings` as a dependency.
6. Never add Limine merely because official Omarchy depends on it.
7. Never copy the official dependency list wholesale.
8. Pin exact upstream commits.
9. Keep patches minimal.
10. Add a test for every patch.
11. Keep upstream runtime and local integration in separate packages.
12. Run package forbidden-path audit before installation.
13. Never auto-install a build that failed tests.
14. Preserve rollback artifacts.
15. Avoid modifying `/etc` unless this SPEC explicitly allows it.
16. Never modify `/etc/os-release`.
17. Never replace SDDM/Plymouth/bootloader configuration.
18. Never assume the user's Hyprland config location without discovery.
19. Keep user settings outside package-owned system directories.
20. Prefer compatibility wrappers over invasive source patches.
21. Prefer source patches over full component rewrites.
22. Report upstream incompatibilities clearly.
23. Run shell/package tests before declaring a milestone complete.
24. Do not preserve legacy code solely because it is already implemented.

---

# 68. First Coding-Agent Prompt

완료된 마일스톤용 코딩 에이전트 지시였다. 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 69. Second Coding-Agent Prompt

완료된 마일스톤용 코딩 에이전트 지시였다. 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 70. Third Coding-Agent Prompt

완료된 마일스톤용 코딩 에이전트 지시였다. 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 71. Fourth Coding-Agent Prompt

완료된 마일스톤용 코딩 에이전트 지시였다. 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 72. Fifth Coding-Agent Prompt

완료된 마일스톤용 코딩 에이전트 지시였다. 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 73. Sixth Coding-Agent Prompt

완료된 마일스톤용 코딩 에이전트 지시였다. 원문은 태그 `v1.0.2` 의 `SPEC.md` 에 있다(`git show v1.0.2:SPEC.md`).

---

# 74. Definition of Done

The project is successful when:

```text
CachyOS
    +
normal existing desktop setup
    +
three controlled Arch packages
```

provides the desired Quattro UX:

```text
SUPER + SPACE -> original/minimally-adapted Quattro launcher
SUPER + K     -> keybinding UI
```

and can be upgraded with:

```text
new upstream Omarchy release
        ↓
rebuild package
        ↓
test
        ↓
optional install
```

without converting the machine into Omarchy.

---

# 75. Final Architecture Statement

The project is **not a launcher port**.

The project is **not a partial Omarchy installer**.

The project is:

> **A continuously rebuildable, CachyOS-safe Arch packaging and compatibility
> layer for selected Omarchy Quattro runtime components.**

The maintenance strategy is:

```text
UPSTREAM
  first

PACKAGE
  what we need

ISOLATE
  CachyOS-specific integration

PATCH
  only incompatibilities

TEST
  every update

INSTALL
  only known-good builds

ROLL BACK
  whenever necessary
```

That is the architecture going forward.

---

# 76. 지원 계약

지원 대상은 `~/.config/hypr/hyprland.lua` 구성이다. **`hyprland.conf` 는
지원하지 않는다**(2026-10-19 결정, 이슈 #5). 업스트림 4.x 가 Lua 전용이고,
`.conf` 는 Lua 를 실행하지 않아 바인딩 주입·셸 자동 기동·Lua toggle 파일이
모두 적용되지 않기 때문이다(2026-08-23 중첩 Hyprland 실측: `source = ...*.lua`
는 파싱되지만 일반 config 키워드 줄로 취급돼 조용히 버려진다).

conf 만 있는 환경에서는 `cachy-omarchy-bindings` 와 `cachy-omarchy-init` 이
아무것도 쓰기 전에 실패하고 `cachy-omarchy-doctor` 가 FAIL 한다. 이전 버전이 만든 `~/.config/cachy-omarchy/hypr/bindings.conf`
는 사용자 파일이므로 지우지 않는다.

Lua toggle 파일을 쓴다고 해서 노트북 뚜껑 동작을 지원한다는 뜻은 아니다. 이
오버레이는 upstream lid-switch 바인딩을 스테이징하지 않으며, clamshell helper 가
출하돼도 뚜껑을 닫는 동작으로 도달하지 않는다(`README.md`의 Session lifecycle).

**업그레이드 (conf 사용자).** 이전 버전이 `hyprland.conf` 에 넣은 관리 블록
(`# >>> cachy-omarchy >>>`)은 사용자 사본 `~/.config/cachy-omarchy/hypr/bindings.conf`
를 source 하므로 업그레이드 직후에도 그대로 동작하지만, 더는 아무도 관리하지
않는다(정본이 사라져 `--force` 로 새로고침할 수 없다). ① `hyprland.lua` 로
옮기고 ② `cachy-omarchy-bindings` 를 다시 실행한 뒤 ③ conf 의 블록과
`bindings.conf` 사본을 직접 지운다. `cachy-omarchy-doctor` 가 남은 블록을 WARN
한다(읽기 전용 안내). 이 도구는 `hyprland.conf` 도 `bindings.conf` 도 수정하거나
지우지 않는다.

