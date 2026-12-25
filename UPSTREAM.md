# Upstream

기계 핀은 `upstream.lock`을 본다. 아래 Version/Tag/Commit 표는 사람이 유지하는
스냅샷이며 `update-upstream` 뒤에는 release date·실측 환경 확인 전까지 stale일 수 있다.
자동화와 패키징의 권위는 항상 `upstream.lock`이다.

| 항목 | 값 |
| --- | --- |
| Repository | https://github.com/basecamp/omarchy.git |
| Version | 4.6.2 |
| Tag | v4.6.2 |
| Commit | `ce72105dcd52e2708d291c824a55683700d11928` |
| Channel | stable |
| Source license | MIT (Copyright David Heinemeier Hansson) |
| Known compatibility patches | `0001-stop-plugin-watcher-on-shell-exit.patch` (Quickshell `Io.Process` orphan cleanup, `docs/RUNTIME_STARTUP.md` §"역사 기록"), `0002-cancel-polkit-flow-before-session-lock.patch` (Polkit 인증 흐름을 세션 잠금 전에 취소), `0003-adapt-menu-keybindings-to-cachy-hyprland.patch` (`omarchy-menu-keybindings` 를 CachyOS Hyprland 설정에 맞춤), `0004-load-helpers-before-toggles.patch` (창 효과 토글이 쓰는 helpers 를 `toggles.lua` 가 직접 로드), `0005-convert-saved-layouts-before-default-change.patch` (4.0.5 레이아웃 파일을 기본값 변경 전에 변환), `0006-offer-only-generated-locales.patch` (생성된 로케일의 언어만 표시), `0007-leave-foreign-locks-and-retry-lock-warning.patch` (다른 프로그램이 이미 잠근 세션에는 셸 잠금을 요청하지 않고, 잠금 실패 알림을 다시 시도), `0009-recover-stranded-lock-without-open-takeover.patch` (잠근 채 죽은 셸의 잠금을 새 셸이 이어받는 동안만 Hyprland 의 잠금 넘겨받기를 허용), `0010-set-browser-without-bundled-extensions.patch` (번들 확장 설치 헬퍼 없이도 설치된 Chromium 계열을 기본 브라우저로 설정), `0011-read-app-versions-with-slashed-data-dirs.patch` (`XDG_DATA_DIRS` 항목이 `/` 로 끝나도 앱 버전을 읽음). 스크린세이버 패키지에는 `0001-draw-bundled-text-for-blank-branding.patch` (공백뿐인 문구 파일이면 기본 문구를 그림) |
| Last tested CachyOS environment | CachyOS, kernel 7.4.0-3-cachyos, Hyprland 0.57.2, Quickshell 0.3.2, Qt 6.12.1. 2026-12-24 핀을 v4.6.2 로 옮기고 재빌드 후 테스트 63개 중 59개 통과·4개 skip(라이브 키 주입)·0개 실패. 헤드리스 sway 에서 셸 기동, 메뉴, 모니터 패널, 스크린세이버를 확인했다. 같은 날 4.6.2-2 를 실제 Hyprland 세션에 설치해 셸 재시작, dock, 화면 잠금과 비밀번호 해제, 스크린세이버를 확인했다. 잠근 채 죽은 셸의 잠금 인계와 절전은 이 핀의 실세션에서 확인하지 않았다. |

이전 핀(`v4.0.5`, `94a8fbc2d`)에 대한 실측 기록은 위 표를 이 핀으로 갱신하기
전 git 히스토리에 남아 있다.

## Moving the pin

`bin/update-upstream` does the whole move in one run, on this repository:

1. resolves the latest stable `vX.Y.Z` tag (the same lookup as
   `bin/check-upstream`), or the release named with `--to X.Y.Z`, and fetches that commit into `build/omarchy`
   (cloned if missing) and checks it out;
2. rewrites `upstream.lock`, the shell `PKGBUILD` (`pkgver`, `_commit`,
   `pkgrel=1` for a new version or an increment for a moved tag), and the shell
   package version in both README tables, then deletes makepkg's stale `src/`,
   `pkg/` and `omarchy/` caches;
3. `bin/build-packages`, then `bin/test-packages` (the whole suite).

If any step fails, the tracked files (the lock, the PKGBUILD and both READMEs)
are restored from `HEAD`, `build/omarchy` goes back to the old pin, and the
`build/` artifacts are put back as they were.
Run with `--keep` to leave the failed state in place while you adapt the
overlay to the new tree (undo with `git checkout HEAD -- upstream.lock
packages/cachy-omarchy-shell/PKGBUILD README.md README.ko-KR.md`). The command
refuses to start if those files have uncommitted edits.

On success, review `git diff`, update the table at the top of this file, and
commit. The list of upstream helpers the closure scanner trusts is not stored:
`bin/list-upstream-helpers` reads `bin/` of `OMARCHY_COMMIT` from
`build/omarchy` whenever the suite needs it.

## Components packaged (M1–M5; `pacman -U` 실설치는 2026-08-17 검증됨 — `docs/RUNTIME_STARTUP.md` §12)

세 패키지로 나뉜다. `cachy-omarchy-screensaver` 는 업스트림 `omarchy-screensaver` 1.3.1(MIT, https://github.com/omacom/omarchy-screensaver)을 소스에서 빌드한다. `cachy-omarchy-shell` 은 핀된 업스트림 트리를, `cachy-omarchy-overlay`
는 CachyOS 통합(공개 명령·compat 적응 카피·기본값·uwsm 세션 드롭인)을 소유한다. 서로 다른 산출물이며
`cachy-omarchy-overlay` 가 `depends=('cachy-omarchy-shell>=4.5.0-2' 'bash')` 로 전자에 의존한다.
실측: `tests/runtime/test_installed_tree.sh` (M5) — 두 아티팩트를 겹쳐 추출해 설치된
것처럼 동작함을 검증. `docs/RUNTIME_STARTUP.md` §9 참조.

### `cachy-omarchy-shell` (`packages/cachy-omarchy-shell/stage-upstream.sh`)

- `shell/` 전체 (Quickshell 셸 트리) → `/usr/share/cachy-omarchy/upstream/shell/`
- `themes/` + `default/themed/` (M9) — 테마 런타임. `colors.toml` 과 `*.tpl` 은
  같이 진화하는 한 쌍이라 반드시 셸과 같은 핀 커밋에서 온다.
- `bin/omarchy-theme-*` + 연쇄 helper (M9) — Tier A(코어 체인)·Tier B(post 훅)를
  스테이징. 4.0.3 의 새 post 훅 중 `omarchy-theme-set-t3code` 는
  자체완결(홈에만 쓰고 T3 Code 상태 디렉터리 부재 시 exit 0)이라 올리고,
  `omarchy-theme-set-hermes` 는 미스테이징 `omarchy-install-hermes-cli` 준비
  프로브와 `hermes-desktop` 을 전제해 제외한다. Tier C(네트워크 설치·/etc 쓰기·하드웨어 전용) 중 plymouth/browser/
  keyboard 훅은 제외하고, `omarchy-theme-set-browser`·`-keyboard` 는 오버레이의
  no-op compat shim 이 대신 메운다. **`omarchy-theme-install/update/remove`는
  0.8.0 부터 스테이징된다** — self-contained 로 재판정됐다(SPEC "Milestone 9 —
  Theme Runtime").
- 유틸리티 플러그인 helper (M10) — clipboard(`omarchy-menu-clipboard`,
  `omarchy-clipboard-{open,paste-text,paste-file}` + launch browser/editor/tui/
  focus-app 전이 closure), emojis(`omarchy-menu-emoji{,-insert}`),
  OSD(`omarchy-osd` + `omarchy-audio-output-volume`/`omarchy-audio-input-mute` +
  mic-LED 가드 `omarchy-brightness-keyboard-mute`). 이후 확장에서
  `omarchy-audio-output-switch`/`omarchy-audio-tuning`(템플릿은
  `$OMARCHY_PATH/default/audio` + speaker-tuning user unit)과 display
  brightness 체인, touchpad/touchscreen 가드를 verbatim 으로 올렸다.
  `omarchy-hw-laptop` 과 monitor-internal 체인(`omarchy-hyprland-monitor-internal`,
  `-internal-mirror`)은 **실제로 스테이징된다**(`stage-upstream.sh:185,186,226`) —
  래퍼가 필요해서 뺀다는 옛 판단은 M10 D6 시점 것이며 이후 뒤집혔다.
  XF86 media 키는 주입하지 않는다 (SPEC "Milestone 10 — Utility Plugin
  Runtime" 과 이어지는 Helper expansion 절).
- 메뉴 `style.bar` + 세션 lock/logout/reboot/shutdown (`omarchy-bar`,
  `omarchy-system-lock`, 4.5.0 부터 하나로 합쳐진 `omarchy-system <logout|reboot|shutdown>`) 과 전이
  (`omarchy-shell-config`, `omarchy-plugin-catalog`,
  `omarchy-hyprland-window-close-all`, `omarchy-state`). `omarchy-system-factory-reset`
  은 Omarchy ISO `@factory` 전제라 넣지 않는다.
- 4.5.0 신규 — `default/i18n/`(번역 카탈로그, `omarchy-i18n`·셸이 읽음),
  `default/input-methods/`(keyboard-layout 위젯의 `indicator.py`, `python-gobject` 필요),
  dock·창 모서리·투명도·애니메이션·작업 공간 레이아웃 헬퍼와 그 Lua 모듈,
  `/usr/share/fonts/omarchy/omarchy.ttf`(메뉴 글리프 글꼴 — 이전 핀에서 빠져 있었다)
- `usr/lib/systemd/user/omarchy-{sleep-lock,recover-internal-monitor}.service` 와 그
  `.wants` 링크 — 기본으로 켜는 업스트림 사용자 유닛 2개(SPEC §17 "User units")와 이들이
  부르는 헬퍼 3개. 나머지 유저 유닛은 제외한다: `crash-watch`(AI 진단),
  `migrate-notify`(Omarchy OS 전용), `fcitx5`(기존 입력기를 교체), `bt-agent`(확인 없는
  페어링), `tailscale-receive`(파일 공유 채택 때 재검토)
- `version` (핀 표시·doctor)
- `default/omarchy/omarchy-menu.jsonc` (메뉴 정의) — 싣지 않은 헬퍼를 부르는 행은 스테이징할 때
  뺀다(`packages/cachy-omarchy-shell/filter-menu.py`)
- `config/omarchy/shell.json` — 핀 커밋 업스트림 원본과 같은 내용이다(v0.2.0 부터 바를
  켠 채 출고). 설치 원본은 아직 `overlay/defaults/shell.json` 사본이며 업스트림 원본을
  직접 설치하도록 바꾸는 일은 이슈 #4 에서 한다.
- `LICENSE` (MIT)

### `cachy-omarchy-overlay` (`packages/cachy-omarchy-overlay/stage-overlay.sh`)

업스트림 소스가 아니라 이 레포에서 새로 작성한 CachyOS 통합 레이어. 소유 파일은
다음 범주다(정확한 목록은 `tests/package/test_overlay_files.sh` 가 단언한다):

- `usr/bin/cachy-omarchy-{bindings,init,doctor}` — 설정·진단 명령 3개.
  `cachy-omarchy-shell`·`cachy-omarchy-launcher` 실행 명령은 삭제됐다(PR #18).
  기동은 업스트림 `omarchy-launch-shell`, IPC 는 `omarchy-shell`, SUPER+SPACE 는
  `omarchy-menu toggle`을 직접 쓴다. `cachy-omarchy-shell`은 패키지 이름으로만 남는다.
- `usr/lib/cachy-omarchy/compat/bin/{omarchy-update-available,
  omarchy-theme-set-browser,omarchy-theme-set-keyboard,
  omarchy-restart-shell}` — compat 적응 카피 4개. 실체는 이 통제 경로에만
  둔다(§44). `omarchy-restart-shell` 은 잠금 인지 재시작을 직접 구현한다
  (세션이 잠긴 동안은 거부).
- `usr/bin/omarchy-{update-available,theme-set-browser,theme-set-keyboard,
  restart-shell}` — compat 실체를 가리키는 상대 심링크 4개.
  `/usr/bin` 은 심링크만 놓는 평평한 뷰이다(§45 개정).
- `usr/share/uwsm/env-hyprland.d/10-cachy-omarchy` — uwsm 세션 환경 드롭인.
  그래픽 세션에 `OMARCHY_PATH=/usr/share/cachy-omarchy/upstream` 을 공급한다(§45).
- `usr/share/cachy-omarchy/hypr/bindings.lua` — `cachy-omarchy-bindings`
  가 사용자 `~/.config/cachy-omarchy/hypr/` 로 복사하는 소스.

`uwsm-app` 은 어느 쪽 패키지도 소유하지 않는다 — `/usr/bin/uwsm-app` 은
uwsm 패키지(`cachy-omarchy-shell` 의 hard depends) 소유다. M3 시절의
`overlay/compat/bin/uwsm-app` shim 은 uwsm 이 필수 의존으로 자리잡으면서 삭제됐다
— shim 이 실제 바이너리를 가리던 문제(`docs/RUNTIME_STARTUP.md` §15.2)의
구조적 해소다.

셸 기동용 systemd 유저 유닛은 기동 전환(SPEC §17 "Shell Autostart", RUNTIME_STARTUP §16)
으로 제거됐다 — 이 패키지는 유닛을 소유하지 않는다. 과거 11개 시점의 실측은
`docs/RUNTIME_STARTUP.md` §9.1 의 역사 기록이다.

`cachy-omarchy-init` 는 post-install 훅이 아니라 사용자가 직접 실행하는 유저 레벨
헬퍼다(SPEC §38) — 상세 계약은 `docs/RUNTIME_STARTUP.md` §9.2.

## Components intentionally excluded

- 공식 `omarchy` / `omarchy-settings` 패키지 자체
- `install/`, `migrations/`, libalpm hooks, `/etc/skel` 마커
- Limine / Snapper / SDDM / Plymouth / `/etc/os-release` 오버라이드
- 공식 `bin/` 전체의 `/usr/bin` 설치
- 테마 Tier C helper 중 plymouth/browser/keyboard 훅(`omarchy-plymouth-set-by-theme`,
  `omarchy-theme-set-browser`, `omarchy-theme-set-keyboard*`) — no-op compat
  shim 으로만 대체
- `omarchy-theme-set-hermes` (4.0.3) — Hermes 설치 체인 전제
  (`tests/data/closure-exceptions.tsv` 에 사유)
- `omarchy-install-ai-*` / `omarchy-remove-ai-*` (4.0.3 신규 메뉴 행) — 기존
  install/remove 계열과 같은 패키지/설치 경로 경계
- XF86 media 키의 자동 주입 (M10 D6)
- `omarchy-system-factory-reset` / `-finish` (Omarchy ISO `@factory` 전제)

바·알림·OSD·idle·lock 플러그인 자체는 업스트림 기본값대로 활성이다.

## Minimum safe subset

CachyOS에서 `omarchy.menu`를 쓰려면 공식 OS가 아니라 **핀된 런타임 트리 + Quickshell + `OMARCHY_PATH` + IPC 래퍼**면 된다. 공식 `omarchy` 패키지는 그 트리에 `omarchy-settings`·부트로더·SDDM을 묶으므로 설치하지 않는다.

## Known limitations (미해결)

현재 제한은 README의 "Known gaps"와 `docs/RUNTIME_STARTUP.md` §6·§23·§26에
기록한다. 4.6.2 의 전체 라이브 Wayland 인수 검증은 아직 수행하지 않았으며(일부 실측은 위 환경 표), 위 환경 표의
자동 테스트 결과와 이전 핀의 공존 실측을 구분한다. 삭제된 §3·§7–§19는
`git show v1.0.2:docs/RUNTIME_STARTUP.md`로 읽는다.

### 역사 기록 (해소됨 — 이 목록에 있었으나 더 이상 제한이 아니다)

> **셸 종료 시 `inotifywait` 자식이 남는다** (해소됨 2026-08-24) —
> Quickshell 0.3.0 의 `Io.Process` 는 종료할 때 자식을 정리하지 않는다(실측:
> quickshell 은 SIGTERM 에 ~250ms 만에 정상 종료하고, 자식은 `systemd --user`
> 로 재부모화된 채 계속 산다). 패치 `0001-stop-plugin-watcher-on-shell-exit.patch`
> 가 `setpriv --pdeathsig TERM --` 로 커널 parent-death signal을 워처에 건다 —
> 셸이 어떻게 죽든 커널이 SIGTERM을 보낸다. 실세션 reload 측정(2026-08-24
> 21:25)에서 옛 워처가 100ms 내 종료, 고아 0 확인. `Component.onDestruction`
> 핸들러도 추가했으나, Quickshell 0.3.0 은 SIGTERM 핸들러가 없어 exit 143 으로
> 즉사하고 QML 엔진 teardown 이 돌지 않으므로 `pdeathsig`가 실제 보증이다.
> 4.5.0 부터는 업스트림이 같은 핸들러와 다음 기동 때의 회수를 직접 하므로, 패치에는
> `pdeathsig` 만 남기고 새 입력 장치 감시자(`InputDevices.qml`)에도 걸었다.

> **테마 Tier C `omarchy-theme-install`/`-update`/`-remove` 제외** (M9 원래 판단) —
> 이 세 helper 도 Tier C("네트워크 설치")로 분류되어 처음엔 제외됐으나, 0.8.0 감사
> 재실측에서 self-contained(`git clone`/`git pull`/`rm -rf` + 이미 스테이징된
> `omarchy-theme-set` 호출뿐, channel/pkg/`omarchy-settings` 의존 없음)임이 드러나
> 스테이징됐다(`SPEC.md` "Milestone 9 — Theme Runtime" 절).
>
> **`omarchy-hw-laptop` 과 monitor-internal 체인 제외** (M10 D6 원래 판단) — CachyOS
> Hyprland 설정이 `~/.local/state/omarchy/toggles/hypr/` 를 source 하지 않아 래퍼가
> 필요하다고 보고 제외했으나, 이후 판단이 뒤집혀 `omarchy-hw-laptop` /
> `omarchy-hyprland-monitor-internal` / `-internal-mirror` 모두 verbatim 스테이징됐다
> (`stage-upstream.sh:185,186,226`).

> **`graphical-session.target` 비활성** (M2·M3) — `uwsm` 부재로 유닛 자동 시작 안 함
> (§17 미검증). 현재는 uwsm 이 `cachy-omarchy-shell` 의 hard depends 이고, systemd
> 유저 유닛 자체가 Hyprland autostart 기동 전환(`docs/RUNTIME_STARTUP.md` §16)으로
> 제거됐다.
>
> **바 억제 미충족 (§4.3)** — 해결이 아니라 **요구사항 폐기**다. v0.2.0(M8) 원칙 0 으로
> 내장 바를 켜서 배포하는 것이 의도된 동작이 됐다(`SPEC.md` "suppression is now the
> opt-out, not the default"). `overlay/defaults/shell.json` 은 `disabledPlugins` 없이
> 업스트림 바 레이아웃을 그대로 싣고, `cachy-omarchy-init` 는 `bar-off` 를 만들지 않으며
> 기존 토글이 있으면 note 만 찍는다(`overlay/bin/cachy-omarchy-init`,
> `tests/runtime/test_init_bar_default.sh`). 이 항목이 달고 있던 "§61 Existing Waybar
> preserved 미충족" 은 2026-08-17 실측으로 뒤집혔다 — waybar 0.15.0 실행 상태에서 바를
> 켠 셸을 띄웠고 waybar 프로세스는 그대로였다. 두 바는 겹치지 않고 쌓인다(예약 36→62px,
> `docs/RUNTIME_STARTUP.md` §17.6). `SPEC.md` §61 해당 항목은 `[x]`.
>
> **`inotify-tools` 미감사 의존** — `PKGBUILD depends` 에 추가됐다
> (`packages/cachy-omarchy-shell/PKGBUILD`). 호출부
> (`PluginRegistry.qml:638`)는 그대로이나 미설치로 인한 WARN 반복은 발생하지 않는다.
>
> **패키지 미설치 상태에서만 검증** — 2026-08-17 실 시스템 `pacman -U` 설치로 해소.
> 위 표의 "Last tested CachyOS environment" 와 `docs/RUNTIME_STARTUP.md` §12 참조.
>
> **M3 런처의 SUPER+K 미구현** — M4 에서 구현됐다. `SPEC.md` §61 "SUPER + K opens
> keybinding UI" 는 `[x]`. 함께 적혀 있던 `uwsm-app` 소유권 서술은 제한이 아니라
> 설명이고, 위 "Components packaged" 에 이미 기록돼 있다.
