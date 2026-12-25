# 헬퍼 명령 감사

시작점: `bin/omarchy-shell`, `bin/omarchy-launch-shell`, `shell/`, `default/omarchy/omarchy-menu.jsonc`.

분류: `SAFE` | `ADAPTED` | `DISABLED`  
조치: `package` | `copy` | `wrapper` | `disable`

감사되지 않은 업스트림 `bin/` 을 `/usr/bin`에 대량 설치하지 말 것. 노출 집합은
`stage-upstream.sh` 가 스테이징하는 감사 완료 부분집합과 정확히 일치한다
(SPEC §44–45).

---

## 기동·IPC (v0.1 핵심)

| command | called from | purpose | deps | class | action |
| --- | --- | --- | --- | --- | --- |
| `omarchy-launch-shell` | Hyprland autostart | `quickshell -n -p $OMARCHY_PATH/shell` + journal + hyprctl 재시도 | quickshell, hyprctl, systemd-cat | SAFE | verbatim 스테이징(#11). autostart 가 직접 부른다 |
| `omarchy-shell` | 핫키, 메뉴, 플러그인 | 기동하지 않음. `qs ipc` 전달 | OMARCHY_PATH, qs, timeout | SAFE | verbatim 스테이징(#11). compat shim 을 대체한다 |
| `omarchy-restart-shell` | 업데이트/디버그 | 기존 qs 인스턴스 kill 후 재기동 | quickshell kill | ADAPTED | wrapper — `overlay/compat/bin/omarchy-restart-shell`이 락 조회·kill·재기동을 직접 구현한다(PR #18). 업스트림 감독자와 이중 기동하지 않도록 `quickshell kill` 로 멈춘다(#11) |
| `quickshell` / `qs` | 위 두 명령 | 엔진 | CachyOS 패키지 | SAFE | package (의존) |

---

## 메뉴·런처

| command | called from | purpose | class | action |
| --- | --- | --- | --- | --- |
| `uwsm-app -- gtk-launch` | `AppLibrary.qml` | 앱 실행 | SAFE | package — uwsm 패키지(`cachy-omarchy-shell` hard depends)의 실제 바이너리. compat shim 삭제됨 |
| `omarchy-remove-launcher-entry` | `AppLibrary.remove` | 앱 목록에서 고른 앱을 지운다. 패키지가 소유한 앱이면 터미널에서 `sudo pacman -Rns` | DISABLED | 올리지 않는다 — 패키지 삭제 경계(`closure-exceptions.tsv`). 앱 목록의 삭제는 실패한다 |
| 메뉴 `action` 문자열 전반 | `omarchy-menu.jsonc` | 테마/락/캡처/네트워크/업데이트 등 | 혼재 | 0.8.0 감사 실측이 "전체 OS 가정" 분류를 뒤집어 캡처·토글·파워프로파일·기본앱·웹앱·DNS·폰트·재시작·테마 설치 등 self-contained 명령을 verbatim 스테이징했다(스테이징 전수·메뉴 전수 표 참조). 남은 DISABLED 는 아래 대표 목록 |

대표 `DISABLED` (전체 OS 가정 — 감사 실측 후에도 verbatim 불가):

```text
omarchy-plymouth-*
omarchy-launch-about
omarchy-reinstall-configs
omarchy-update / omarchy-update-firmware / omarchy-pkg-*
omarchy-install-* / omarchy-remove-*
omarchy-channel-* / omarchy-setup-security-* / omarchy-system-factory-reset
omarchy-branding-* / omarchy-theme-bg-install / omarchy-plymouth-*
```

`systemctl suspend|hibernate` 등 표준 명령은 SAFE. `omarchy-system-lock` 과 `omarchy-system <logout|reboot|shutdown>`(4.5.0 에서 셋이 하나로 합쳐짐)은 메뉴 세션 경로로 스테이징한다. `omarchy-system-factory-reset` 은 Omarchy ISO `@factory` 전제라 올리지 않는다. `omarchy-system-lock` 은 `omarchy-apply-lock` 없이는 아무것도 잠그지 않으므로 둘을 같이 올린다 — 업스트림은 후자를 `install/config/lockscreen-pam.sh` 로 한 번 돌리는데 우리는 업스트림 설치 스크립트를 쓰지 않아 그 자리가 비어 있었다.

---

## 키바인딩 UI

| command | called from | purpose | class | action |
| --- | --- | --- | --- | --- |
| `omarchy-menu-keybindings` | 메뉴 `learn.keybindings` | `hyprctl binds` + Lua 캐시 + 검색 메뉴 | ADAPTED | SUPER+K / 메뉴 action 모두 패치 0003 이 적용된 업스트림 `omarchy-menu-keybindings` 를 부른다(셸 패키지 스테이징 + 업스트림 `omarchy-shell` + 스테이징 `omarchy-menu-select`/`omarchy-cmd-present`). **M4 실측 완료**(아래). 데이터 수집만 CachyOS Hyprland 설정에 맞춘다 |
| `omarchy-menu-tmux-keybindings` | 메뉴 | Tmux 전용 | SAFE | package — 0.8.0 verbatim stage. tmux(opt) 바인딩 검색. config/tmux 폴백 미출시지만 사용자 설정 없으면 exit 1 로 degrade |
| `omarchy-menu-herdr-keybindings` | 메뉴 | Herdr 전용 | DISABLED | disable |

별도 QML 키바인드 플러그인은 없다. UI는 이 헬퍼(+ 메뉴 오버레이)다.

### M4 실측 (핀 @ f0020448, 호스트 hyprland 0.56.2-1)

호출 그래프 (핀된 스크립트 줄 단위 정독 + 호스트 실행으로 확인):

- `omarchy-menu-keybindings`
  - 동적 수집: **plain `hyprctl binds`** (`-j` 아님 — 업스트림 주석: Hyprland
    0.56.0 의 binds JSON 은 필드 정렬이 깨진다). awk 파싱.
  - Lua 캐시: `omarchy-cmd-present lua` 가드 → `lua` heredoc 이
    `~/.config/hypr/hyprland.lua` 를 가짜 `hl` 샌드박스로 `pcall(dofile)`.
    **`opts.description` 이 있는 bind 만 기록.** 조인 키 `modmask,description`.
  - `code:NNN` 해석: `xkbcli compile-keymap` (+ 하드코딩 폴백 테이블).
  - 정적 행: SHIFT ALT L/D (web app copy/download) 2개 하드코딩.
  - 캐시: `${XDG_CACHE_HOME:-~/.cache}/omarchy/keybindings-<sha256>.records`.
    dynamic 이 비면 refresh 실패 → 캐시 파일을 남기지 않는다.
  - 선택 후 dispatch: `hyprctl dispatch` (exec/sendshortcut 경로는 `jq -Rnr @json`
    으로 Lua 문자열 인용 — `lua_string()`).
  - `--print`/`-p`: 메뉴 없이 목록만 출력.
- `omarchy-menu-select` — payload 는 `perl -MJSON::PP` (2회 호출),
  `omarchy-shell shell summon omarchy.menu "$payload"`, doneFile 0.05s 폴링,
  selectionFile 출력 또는 exit 1.
- `omarchy-cmd-present` — `command -v` 루프뿐.
- **gum 미사용** — 세 스크립트에 `gum` 0 매치(grep 실측). 이 경로의 선택 UI 는
  TUI 가 아니라 메뉴 오버레이(`summon omarchy.menu` select mode)다.

호스트 실측 (CachyOS, `~/.config/hypr/hyprland.lua` 만 사용):

- 호스트 설정은 hyprland.lua 뿐. `hl.bind` 30개, **description 0개**.
- `hyprctl binds` 는 48개 bind 를 전부 `dispatcher: __lua` + 빈 description +
  숫자 arg 로 보고.
- 스크립트의 `[[ -z $description && $dispatcher == "__lua" ]] && continue` 가
  이 48개를 **전부 drop**.
- 재현: `XDG_CACHE_HOME=$(mktemp -d) PATH=<pin>/bin:$PATH omarchy-menu-keybindings --print`
  → **정적 2행만** 출력, 캐시 파일 없음, exit 0.
- 결론: 업스트림은 description 달린 Omarchy lua 설정을 가정한다 (SPEC §57).
  시각/런타임(`omarchy-menu-select` + `summon omarchy.menu`)은 유지하고
  **데이터 수집만 적응**하는 패치(`packages/cachy-omarchy-shell/0003-…patch`)가 그 산출물이다.
- 보안(트레이드오프): 사용자 `hyprland.lua` 스캔은 업스트림과 같이 `pcall(dofile)`
  로 실행한다. 가짜 `hl` 을 주지만 표준 라이브러리는 제한하지 않는다. 캐시 미스가
  날 때마다(`hyprctl binds` 가 바뀐 뒤 첫 실행) 사용자 `hyprland.lua` 와
  `bindings.lua` 의 최상위 코드(`os.execute`, `io` 등)가 사용자 권한으로 다시
  실행된다. `hl.*` 부작용은 noop 으로 막힌다. 사용자 자신의 설정은 신뢰 경계가
  아니라는 결정(이슈 #5)에 따라 이전의 `loadfile(config, "t", env)` 제한 환경은
  제거했다. 스캔 오류는 stderr 한 줄로 드러나고 부분 결과는 캐시되지 않는다.

호스트 도구 실측: `hyprctl` `lua` `jq` `xkbcli` `perl`(JSON::PP) `awk` `sort`
`sha256sum` 모두 존재. `gum` 도 설치돼 있으나 이 경로는 부르지 않는다.

---

## 셸 인프라 (기본 활성 플러그인이 부름)

idle/lock/osd/battery는 업스트림 기본값대로 활성이다. 아래 helper는 기본 활성
플러그인에서도 호출된다.

| command | plugin | class | action |
| --- | --- | --- | --- |
| `omarchy-launch-screensaver` | idle | SAFE | package (4.6.2). 본체는 `cachy-omarchy-screensaver` 패키지다 |
| `omarchy-system-lock` | idle | SAFE | package — 메뉴와 같은 잠금 경로. `omarchy-apply-lock`의 PAM 설정이 전제 |
| `omarchy-system-wake` | idle / lock | SAFE | package (0.11.0). idle 플러그인 종료 경로와 lock 플러그인의 `runWake()` 양쪽이 부른다. 자체 체인(brightness-display/brightness-keyboard/hyprland-monitor-clamshell) 전부 staged |
| `omarchy-hyprland-session-locked` | lock | SAFE | package (4.5.0-7). 컴포지터가 세션 잠금을 쥐고 있는지 본다. 아래 헬퍼만 부른다 |
| `omarchy-hyprland-session-lock-stranded` | lock | ADAPTED | package (4.5.0-7), 패치 0009. 셸이 뜰 때 `strandedLockCheckProc` 가 부른다. 잠근 채 죽은 셸의 잠금이면 새 셸이 이어받게 한다. 다른 quickshell 이나 알려진 잠금 프로그램이 살아 있으면 보류한다. 이어받는 동안만 `misc:allow_session_lock_restore` 를 켠다(`RUNTIME_STARTUP.md` §26) |
| `omarchy-brightness-keyboard` | lock | SAFE | package (0.11.0). lock 의 `runBlank()` 가 부른다. `omarchy-osd`(staged)만 호출 |
| `omarchy-battery-low` | battery | SAFE | package — v0.9. battery 플러그인(기본 활성)이 10% 이하에서 부른다. 체인은 omarchy-notification-send + omarchy-hook 뿐이라 verbatim |
| `omarchy-powerprofiles-set` | battery | SAFE | package — `omarchy-powerprofiles-list`와 함께 스테이징 |
| `omarchy-notification-send` | 여러 패널 | SAFE | package — M8 Tier B. `omarchy-reminder` 와 `omarchy-theme-set` 이 부른다(실측). 알림 표시 자체는 셸 플러그인 정책이지 이 helper 의 스테이징 여부와 별개다 |
| `omarchy-shell osd ...` | AppLibrary 런치 OSD | OPTIONAL | osd 플러그인 정책에 따름 |
| `omarchy-osd` | osd 패널 | M10: stage | `omarchy-shell -q osd show <jq payload>` 얇은 프런트. volume/mic-mute helper 와 함께 채택. display brightness 체인은 이후 verbatim 확장에서 채택 |

### M10 스테이징 목록 (verbatim, `$OMARCHY_PATH/bin`)

`packages/cachy-omarchy-shell/stage-upstream.sh` 의 M10 슬라이스 — 회귀는
`tests/package/test_staged_helpers.sh` + `test_makepkg.sh` 가 단언한다.
전체 스테이징 집합은 아래 전수 표가 권위다.

| helper | plugin | class | note |
| --- | --- | --- | --- |
| `omarchy-menu-clipboard` | clipboard | SAFE | `shell toggle omarchy.clipboard` 얇은 프런트 |
| `omarchy-clipboard-paste-text` / `-paste-file` | clipboard | SAFE | 선택 시에만 `wl-copy`/`wtype` (D4). `wtype || true` 는 선언된 upstream 예외 (P08 범위 밖) |
| `omarchy-clipboard-open` | clipboard | SAFE | URL→launch-browser, text→launch-editor, image→`omasnap`(AUR `omasnap-bin`, 미설치 시 명시적 127) |
| `omarchy-launch-browser` / `-editor` / `-tui` / `omarchy-hyprland-focus-app` | clipboard 전이 closure | SAFE | xdg-utils(hard depends) + uwsm-app(uwsm 패키지) 사용 |
| `omarchy-menu-emoji` / `-emoji-insert` | emojis | SAFE | 선택 시 copy+type 1회, 취소 무부작용 |
| `omarchy-osd` | osd | SAFE | 직접 IPC 프런트. shell 실패는 non-zero 전파 |
| `omarchy-audio-output-volume` / `-input-mute` | osd audio bridge | SAFE | pactl(pipewire-pulse)/wpctl(wireplumber). debounce 파일은 runtime dir |
| `omarchy-brightness-keyboard-mute` | input-mute closure | SAFE | mic-mute LED 가드. LED/brightnessctl 부재 시 no-op |
| `omarchy-audio-output-switch` / `-set-default` / `-tuning` | osd audio bridge | SAFE | 출력 순환 + 전이. tuning `on` 만 사용자 pipewire/systemd --user 템플릿을 복사한다. `restart-audio` 는 stale daemon drop-in 경로 |
| `omarchy-brightness-display*` / `omarchy-hw-display` | monitor | SAFE | 내부 `brightnessctl`(optdepend) · 외부 `ddcutil` · Apple `asdcontrol`. `omarchy-monitor-state` 가 이미 부름 |
| `omarchy-hw-touchpad` / `-touchscreen` + toggle | hardware | SAFE | 메뉴 `when` 가드 + `hyprctl eval` 즉시 토글. `hw-laptop`/모니터 체인은 0.8.0 에서 verbatim 으로 회수(아래) |

### 0.8.0 verbatim 확장 (감사 실측 회수)

`stage-upstream.sh` helpers 배열에 55개 helper 를 추가한 슬라이스. 출처는
감사 에이전트가 업스트림 `bin/` 본문을 정독해 "공식 omarchy 전체 OS 가정"
분류를 뒤집은 실측이다. 전부 업스트림 원본 그대로(verbatim) 올리며
`/usr/bin` 노출 집합은 스테이징 집합과 같다(SPEC §45). 회귀는
`tests/package/test_staged_helpers.sh`(`tests/data/staged-helpers.tsv`)·`test_makepkg.sh`·
`test_usr_bin_helpers.sh` 가 단언하고, 감사 일관성은
`tests/runtime/test_command_audit.sh` 가 단언한다. 전체 집합은 아래 전수 표이고,
메뉴 가시 행은 메뉴 전수 표에서 SAFE 로 재분류됐다.

| 묶음 | helper | class | note |
| --- | --- | --- | --- |
| 캡처 | `omarchy-capture-qr`/`-text`/`-screenshot`/`-screenrecording`/`-with-webcam` + `-region`/`-webcam-list`/`-webcam-resize` 전이 | SAFE | hyprpicker/slurp/grim + wl-copy. gpu-screen-recorder/tesseract/zbarimg/mpv/ffmpeg(opt) 부재 시 조용히 빈 결과·exit 1 |
| 하이프랜드 토글 | `omarchy-hyprland-window-gaps-toggle`/`-single-square-aspect-toggle`/`-workspace-layout-toggle`/`-monitor-internal`/`-internal-mirror` + `omarchy-hyprland-toggle`/`-toggle-enabled`/`-toggle-disabled`/`-monitor-laptop`/`-monitor-external-active` 전이 | SAFE | `omarchy-hyprland-toggle` 의 on() 이 `$OMARCHY_PATH/default/hypr/toggles/$FLAG.lua` 를 복사 — 같은 배치에서 `default/hypr/toggles/`(flags·window-no-gaps·single-window-aspect-ratio) 를 ship. `workspace-layout-toggle` 은 `hyprctl keyword` 폴백이라 토글 helper 미사용 |
| 가시성/잠금 토글 | `omarchy-toggle-bar`/`-screensaver` + `omarchy-toggle` 디스패처; `omarchy-toggle-idle`/`-nightlight`/`-notification-silencing` | SAFE | `omarchy-toggle` 은 `~/.local/state/omarchy/toggles/$FLAG` 파일 플립(순수 사용자 상태). `toggle-crash-capture` 는 미출시 user unit 이 필요해 제외, `toggle-hybrid-gpu` 는 `omarchy-pkg-add` cascade 로 제외 |
| 파워프로파일 | `omarchy-powerprofiles-list`/`-set` | SAFE | powerprofilesctl + busctl(UPower). `-set` 이 `-list` 전이 |
| 기본 앱 | `omarchy-default-browser`/`-editor`/`-terminal` | SAFE | xdg-settings/xdg-terminal-exec + 사용자 상태. omarchy-* 의존 0 |
| 웹앱/TUI 런치 | `omarchy-launch-webapp`(keystone)/`-config-editor`/`-discord-community` + `omarchy-webapp-install`/`-remove`/`omarchy-tui-install`/`-remove` | SAFE | `launch-webapp` 가 .desktop Exec 추출 → `uwsm-app --app=$url`. `webapp-install`·`tui-install` 이 gum(런타임 불변)+curl+gtk-update-icon-cache |
| 하드웨어 탐지 | `omarchy-hw-laptop`/`-webcam`/`-dell-xps-haptic-touchpad` | SAFE | sysfs/DMI/hyprctl 읽기 전용 when/checked 프로브. `hw-laptop` 행 action 은 monitor-internal 스크립트(스테이징됨) — cascade 정합. `hw-fingerprint`/`-hybrid-gpu` 는 action 이 미스테이지드 설치 스크립트라 제외 |
| 단독 self-contained | `omarchy-menu`/`-timezone`/`-tmux-keybindings`, `omarchy-dns`, `omarchy-font-current`/`-list`, `omarchy-hibernation-available`, `omarchy-refresh-config`, `omarchy-restart-bluetooth`/`-wifi`/`-trackpad`, `omarchy-update-time`, `omarchy-sudo-passwordless` | SAFE | 표준 도구 + 이미 staged helper 만. `sudo-passwordless` 는 self-contained 이고 패스워드리스 sudo 를 부여하는 보안 민감 토글. `hibernation-available` 은 `omarchy_resume.conf` 부재 시 exit 1 로 행 숨김(기능 caveat) |
| 테마 사용자 설치 | `omarchy-theme-install`/`-remove`/`-update` | SAFE | git clone/pull + `omarchy-theme-set`(staged). SPEC §44 Tier C "network installs" 제외에서 회수 — 스크립트는 self-contained, channel/pkg 인프라 미사용 |

정책 참고: `omarchy-pkg-present` 는 `pacman -Q` 루프 자체는 동작하지만, 가드
통과 시 미스테이지드 `omarchy-pkg-install`/`-remove` 행이 드러나 cascade 실패하는
`omarchy-hw-laptop` 반증과 동일 패턴이라 올리지 않는다(메뉴 전수 표 참조).

---

## 정책

1. 기동·IPC·앱 실행만 래퍼로 살린다.
2. 메뉴 JSONC의 Omarchy-OS 액션은 끄거나 실패해도 셸이 죽지 않게 둔다(업스트림이 이미 명령 실패를 어떻게 다루는지는 M3에서 실측).
3. `omarchy-settings`가 제공하는 `omarchy-debug*`는 패키징하지 않는다.
4. 공식 `bin/` 전체를 `/usr/bin`에 설치하지 않는다.
5. `omarchy-launch-tui`/`omarchy-default-terminal`/`omarchy-launch-floating-terminal-with-presentation`
   는 스테이징돼 배포되지만 `xdg-terminal-exec` 없이는 전부 실패한다 — v0.9 에서는
   AUR 전용이라 `optdepends` 였고, 공식 저장소(extra)로 옮겨진 뒤 4.5.0-1 부터 `depends` 다. v0.9 실행 환경은 실측 시점에 `xdg-terminal-exec` 미설치였고 세 헬퍼
   모두 실제로 깨져 있었다 — 스캐너가 없었으면 안 드러났을 라이브 간극.

---

## 스테이징 전수 (`$OMARCHY_PATH/bin` + `/usr/bin` 심링크)

아래 표가 **스테이징 집합의 권위**다. 출처는 `packages/cachy-omarchy-shell/stage-upstream.sh`
의 `helpers=(` 배열 하나이며, 그 배열이 스테이징과 `/usr/bin` 노출을 동시에 정의한다
(SPEC §45). 즉 이 표의 명령은 전부 사용자 PATH 에 실제로 올라간다.

바로 아래 "메뉴 노출 전수" 와는 목적이 다르다. 그쪽은 *메뉴에 보이는* 이름을 빠짐없이
분류하고(대부분 DISABLED — 바이너리를 안 올리므로 실행 시 실패한다), 이쪽은 *우리가
올린* 것을 빠짐없이 분류한다. 두 집합은 일부만 겹치며, 겹치는 행의 분류는 서로 같아야
한다. 세 조건 모두 `tests/runtime/test_command_audit.sh` 가 단언한다.

전부 업스트림 원본을 그대로(verbatim) 올리므로 분류는 `SAFE` / `package` 다 — 적응
카피(`ADAPTED` / `wrapper`)는 이 배열이 아니라 `overlay/bin` 과
`/usr/lib/cachy-omarchy/compat/bin` 에 있다.

<!-- STAGED_AUDIT_BEGIN -->
| command | class | action | 왜 올렸나 |
| --- | --- | --- | --- |
| `omarchy-agent-logo` | SAFE | package | 4.6.2 verbatim stage. 에이전트 패널의 로고 경로 |
| `omarchy-agent-usage-claude` | SAFE | package | agents 패널 수집기. 해당 CLI 부재 시 조용히 빈다 |
| `omarchy-agent-usage-codex` | SAFE | package | agents 패널 수집기. 해당 CLI 부재 시 조용히 빈다 |
| `omarchy-agent-usage-fireworks` | SAFE | package | agents 패널 수집기. 해당 CLI 부재 시 조용히 빈다 |
| `omarchy-agent-usage-update` | SAFE | package | agents 패널 (M8 Tier B). CLI 별 수집기를 부른다 |
| `omarchy-apply-lock` | SAFE | package | 잠금 화면 PAM 서비스를 만든다 (`requires-sudo`). `omarchy-system-lock` 의 전제 — 없으면 lock IPC 가 `missing-pam` 으로 물러난다. `cachy-omarchy-init` 이 파일 부재 시에만 부른다 |
| `omarchy-audio-input-mute` | SAFE | package | M10 OSD audio bridge. `brightness-keyboard-mute` 를 무조건 부른다 (D7) |
| `omarchy-audio-input-set-default` | SAFE | package | 0.10.0. Audio 패널 입력 기본값. output-set-default 의 입력측 대칭. wpctl/pactl 로 default + 앱 스트림만 이동. 외부 omarchy 의존 0 |
| `omarchy-audio-mv7plus` | SAFE | package | 4.6.2 verbatim stage. Shure MV7+ 마이크 DSP 패널 |
| `omarchy-audio-output-set-default` | SAFE | package | audio-output-switch 전이. wpctl/pactl 로 default + 앱 스트림만 이동 |
| `omarchy-audio-output-sink` | SAFE | package | 바 audio 위젯이 bare name 으로 부름 (M8 Tier A) |
| `omarchy-audio-output-switch` | SAFE | package | 출력 순환. `audio-tuning fronted-sink` 로 튜닝 물리 싱크를 목록에서 뺀다 |
| `omarchy-audio-output-volume` | SAFE | package | M10 OSD audio bridge. pactl/wpctl. debounce 파일은 runtime dir |
| `omarchy-audio-sink-availability` | SAFE | package | 0.10.0. Audio 패널 싱크 선택 목록. `omarchy-audio-tuning`(staged) fronted-sink 만 호출 |
| `omarchy-audio-tuning` | SAFE | package | 노트북 스피커 튜닝. `on` 만 `~/.config/pipewire` + user unit 템플릿을 복사. 데이터는 `$OMARCHY_PATH/default/audio` |
| `omarchy-bar` | SAFE | package | 메뉴 `style.bar` position/transparent. layer-shell 네임스페이스 `omarchy-bar` 와 동명·별개 |
| `omarchy-bar-text-color` | SAFE | package | v0.12.0. `Bar.qml:834` 가 `requestedTransparent` 일 때만 부른다. 이미 스테이징된 `omarchy-cmd-present` 만 부르는 self-contained 스크립트. `magick`(ImageMagick, OPT) 부재 시 fallback() 으로 테마 전경색을 반환한다 |
| `omarchy-battery-limit` | SAFE | package | 4.6.2 verbatim stage. 배터리 충전 한도 |
| `omarchy-battery-low` | SAFE | package | v0.9. battery 플러그인(기본 활성)이 10% 이하에서 부른다. 체인은 omarchy-notification-send + omarchy-hook 뿐이라 verbatim |
| `omarchy-battery-status` | SAFE | package | 0.10.0. Power 패널 구동 기계. Panel.qml:210 이 --shell 을 무조건 호출. 외부 omarchy 의존 0(upower + sysfs) |
| `omarchy-bluetooth` | SAFE | package | 4.6.2 verbatim stage. 블루투스 패널 |
| `omarchy-bluetooth-device` | SAFE | package | 0.10.0. 바 Bluetooth 위젯 pair/connect/disconnect/forget. `omarchy-bluetooth-power`(staged)만 호출. bluetoothctl(opt) |
| `omarchy-bluetooth-power` | SAFE | package | 0.10.0. 바 Bluetooth 위젯 전원 제어. 외부 omarchy 의존 0(rfkill/bluetoothctl만). rfkill 소프트 블록으로 재부팅 후에도 상태 유지 |
| `omarchy-brightness-display` | SAFE | package | 포커스 모니터 밝기. 내부 backlight / DDC / Apple 로 분기. 바 `omarchy-monitor-state` 가 부름 |
| `omarchy-brightness-display-apple` | SAFE | package | brightness-display Apple 분기. `sudo asdcontrol`(부재 시 실패) |
| `omarchy-brightness-display-ddc` | SAFE | package | brightness-display 외부 모니터 분기. `ddcutil` optdepend |
| `omarchy-brightness-keyboard` | SAFE | package | 0.11.0. `off`/`restore` 만 실제로 닿는다 — lock 플러그인 `runBlank()`(off, `Service.qml:411`)와 `omarchy-system-wake`(restore)가 부른다. `up`/`down`/`cycle` 은 업스트림 `default/hypr/bindings/media.lua`의 XF86Kbd* 바인딩 전용인데, 이 오버레이는 `default/hypr/bindings/`를 스테이징하지 않으므로(`stage-upstream.sh`는 `default/hypr/toggles/` 와 toggles seam 이 require 하는 `.lua` 6개만 올린다) 트리거가 없다. `omarchy-osd`(staged)만 호출, brightnessctl(OPT) |
| `omarchy-brightness-keyboard-mute` | SAFE | package | M10 mic-mute LED 가드. LED/brightnessctl 부재 시 no-op |
| `omarchy-capture-qr` | SAFE | package | 0.8.0 캡처. hyprpicker/slurp/grim + wl-copy. zbarimg(opt) 부재 시 빈 결과 |
| `omarchy-capture-region` | SAFE | package | 0.8.0 캡처 전이. hyprctl/jq/slurp/grim 영역 선택 |
| `omarchy-capture-screenrecording` | SAFE | package | 0.8.0 캡처. gpu-screen-recorder/mpv/ffmpeg(opt) 부재 시 조용히 빈다 |
| `omarchy-capture-screenrecording-process` | SAFE | package | 4.5.0. 녹화 프로세스를 실행 파일 경로로 확인하고 신호를 보낸다. capture-screenrecording 전이 |
| `omarchy-capture-screenrecording-with-webcam` | SAFE | package | 0.8.0 캡처. capture-webcam-list + capture-screenrecording 얇은 프런트 |
| `omarchy-capture-screenshot` | SAFE | package | 0.8.0 캡처. 4.5.0 부터 `omasnap`(AUR `omasnap-bin`)을 exec 한다 — 미설치 시 127, 폴백 없음 |
| `omarchy-capture-text` | SAFE | package | 0.8.0 캡처. slurp/grim + tesseract(opt) 부재 시 exit 1 |
| `omarchy-capture-webcam-list` | SAFE | package | 0.8.0 캡처 전이. v4l2-ctl(opt) 웹캠 목록 |
| `omarchy-capture-webcam-resize` | SAFE | package | 0.8.0 캡처 전이. ffmpeg/opt 웹캠 해상도 |
| `omarchy-clipboard-open` | SAFE | package | M10 clipboard. URL→browser, text→editor, image→`omasnap`(부재 시 127) |
| `omarchy-clipboard-paste-file` | SAFE | package | M10 clipboard. 선택 시에만 `wl-copy`/`wtype` (D4) |
| `omarchy-clipboard-paste-text` | SAFE | package | M10 clipboard. 선택 시에만 `wl-copy`/`wtype` (D4) |
| `omarchy-cmd-browser-handoff` | SAFE | package | 4.0.5. launch-browser/launch-webapp 가 부른다. 실행 중 크로미움 계열의 SingletonSocket 으로 URL 을 넘기고 실패하면 비정상 종료 → 호출자가 새로 띄운다. socat 부재도 같은 fallback. 새 omarchy-* 의존 0 |
| `omarchy-cmd-default-browser` | SAFE | package | 4.0.5. launch-browser/launch-webapp/default-browser/remove-browser 가 부른다. mimeapps.list 를 읽어 기본 브라우저 desktop ID 출력, 없으면 xdg-settings/xdg-mime. 새 omarchy-* 의존 0 |
| `omarchy-cmd-editor-mimetypes` | SAFE | package | 4.6.2 verbatim stage. 기본 편집기 MIME 연결 |
| `omarchy-cmd-missing` | SAFE | package | 0.11.0. `command -v` 부재 가드(cmd-present 의 반대). 헬퍼들의 `if omarchy-cmd-missing X` 가드가 부른다 — 없으면 127 로 끝나 bash `if` 가 거짓으로 읽고 가드를 통과해 버린다(fail-safe 붕괴) |
| `omarchy-cmd-present` | SAFE | package | `command -v` 루프뿐인 가드. 여러 helper 와 메뉴 `when` 이 부른다 |
| `omarchy-cmd-terminal-cwd` | SAFE | package | 4.6.2 verbatim stage. 활성 터미널의 작업 디렉터리 |
| `omarchy-default-browser` | SAFE | package | 0.8.0 기본 앱. xdg-settings default-web-browser. omarchy-* 의존 0 |
| `omarchy-default-editor` | SAFE | package | 0.8.0 기본 앱. ~/.local/state/omarchy/defaults/editor 사용자 상태 |
| `omarchy-default-terminal` | SAFE | package | 0.8.0 기본 앱. xdg-terminal-exec + ~/.config/xdg-terminals.list |
| `omarchy-device-touchpad` | SAFE | package | 4.6.2 verbatim stage. 터치패드 켜기/끄기 |
| `omarchy-device-touchscreen` | SAFE | package | 4.6.2 verbatim stage. 터치스크린 켜기/끄기 |
| `omarchy-dns` | SAFE | package | 0.8.0. nmcli/systemctl/resolved DNS 설정. Omarchy 의존 0 |
| `omarchy-dock` | SAFE | package | 4.5.0. dock 위치·자동 숨김·고정 앱. `omarchy-shell-config` 로 사용자 shell.json 만 고친다 |
| `omarchy-font-current` | SAFE | package | 0.8.0. fc-match 단일 호출 |
| `omarchy-font-list` | SAFE | package | 0.8.0. fc-list 단일 호출 |
| `omarchy-git-url-check` | SAFE | package | 4.0.1. theme-install/plugin-add 가 clone 전 URL 을 검증할 때 부르는 순수 bash 가드 — `<helper>::<address>` 와 비허용 스킴(ext/fd 등 git remote helper 실행 통로) 차단. 외부 omarchy 의존 0 |
| `omarchy-hibernation-available` | SAFE | package | 0.8.0. /proc/swaps + /sys 읽기 전용 프로브. omarchy_resume.conf 부재 시 exit 1 |
| `omarchy-hook` | SAFE | package | M9 theme-set post 훅 디스패처 (실측: theme-set 이 부름) |
| `omarchy-hw-clamshell` | SAFE | package | 0.11.0. 클램셸(뚜껑 닫힘 + 외부 모니터) 판정. `omarchy-hw-laptop-closed` + `omarchy-hw-external-monitors`(둘 다 staged) 만 부르는 순수 조합 프로브 |
| `omarchy-hw-dell-xps-haptic-touchpad` | SAFE | package | 0.8.0 hw 가드. omarchy-hw-match + /sys/bus/i2c. 행 action 은 cmd-present opt-in |
| `omarchy-hw-display` | SAFE | package | `/sys/class/backlight` 에서 패널 장치 이름. brightness-display 내부 경로 |
| `omarchy-hw-external-monitors` | SAFE | package | 0.11.0. `hyprctl monitors -j` 로 외부 모니터 연결 여부만 읽는 순수 프로브. 외부 의존 0 |
| `omarchy-hw-laptop` | SAFE | package | 0.8.0 hw 가드. /proc/acpi + DMI sysfs. laptop-display/mirror 행 action 은 monitor-internal 스크립트(스테이징됨) |
| `omarchy-hw-laptop-closed` | SAFE | package | 0.11.0. `/proc/acpi` 읽기뿐인 순수 프로브. 뚜껑 닫힘 판정 |
| `omarchy-hw-match` | SAFE | package | DMI product name/family 부분 일치. audio-tuning match 가 부름 |
| `omarchy-hw-match-device-tree` | SAFE | package | 4.6.2 verbatim stage. device tree 하드웨어 판별 |
| `omarchy-hw-recover-internal-monitor` | SAFE | package | `omarchy-recover-internal-monitor.service` 가 세션 시작 전에 부른다. 외부 모니터가 없으면 `internal-monitor-disable.lua` 토글만 지운다 |
| `omarchy-hw-touchpad` | SAFE | package | `hyprctl devices -j` + jq. 메뉴 `when` 과 toggle-input-device 가 부름 |
| `omarchy-hw-touchscreen` | SAFE | package | `hyprctl devices -j` + jq. 메뉴 `when` 과 toggle-input-device 가 부름 |
| `omarchy-hw-webcam` | SAFE | package | 0.8.0 hw 가드. capture-webcam-list 전이 1행 |
| `omarchy-hyprland-animations-off` | SAFE | package | 4.6.2 verbatim stage. 애니메이션 꺼짐 판별 |
| `omarchy-hyprland-corners` | SAFE | package | 4.5.0. 창 모서리 toggle 조각을 상태 디렉터리에 복사하고 Hyprland 를 다시 읽는다 |
| `omarchy-hyprland-focus-app` | SAFE | package | M10 clipboard 전이 closure |
| `omarchy-hyprland-monitor-clamshell` | SAFE | package | 0.11.0. 뚜껑 닫기(switch:off:Lid Switch). disable_internal() 이 toggles/hypr/*.lua 를 쓰고 hyprctl reload. v0.11 toggles seam 위에 선다 |
| `omarchy-hyprland-monitor-external-active` | SAFE | package | 0.8.0 하이프랜드 토글 전이. hyprctl monitors -j 외부 활성 검사 |
| `omarchy-hyprland-monitor-focused` | SAFE | package | brightness-display 가 포커스 모니터 이름을 얻을 때 부름 |
| `omarchy-hyprland-monitor-focused-apple` | SAFE | package | brightness-display Apple 분기 가드 |
| `omarchy-hyprland-monitor-identity` | SAFE | package | 4.6.2 verbatim stage. 모니터 식별 |
| `omarchy-hyprland-monitor-internal` | SAFE | package | 0.8.0 하이프랜드 토글. 내부 모니터 on/off. hyprland-toggle + monitor-laptop/-external-active 전이 |
| `omarchy-hyprland-monitor-internal-mirror` | SAFE | package | 0.8.0 하이프랜드 토글. 내부 미러. 동일 전이 체인 |
| `omarchy-hyprland-monitor-laptop` | SAFE | package | 0.8.0 하이프랜드 토글 전이. hyprctl 로 내부 패널 이름 |
| `omarchy-hyprland-monitor-layout` | SAFE | package | 4.6.2 verbatim stage. 모니터 배치 |
| `omarchy-hyprland-monitor-persist` | SAFE | package | 4.6.2 verbatim stage. 모니터 설정 저장 |
| `omarchy-hyprland-monitor-resolution` | SAFE | package | 4.6.2 verbatim stage. 모니터 해상도 |
| `omarchy-hyprland-monitor-rotate` | SAFE | package | 4.6.2 verbatim stage. 모니터 회전 |
| `omarchy-hyprland-monitor-scaling` | SAFE | package | 바 monitor 위젯 (M8 Tier A) |
| `omarchy-hyprland-toggle` | SAFE | package | 0.8.0 하이프랜드 토글 디스패처. $OMARCHY_PATH/default/hypr/toggles/$FLAG.lua 복사. 순수 사용자 상태 |
| `omarchy-hyprland-toggle-disabled` | SAFE | package | 0.8.0 하이프랜드 토글 전이. 토글 플래그 부재 검사 |
| `omarchy-hyprland-toggle-enabled` | SAFE | package | 0.8.0 하이프랜드 토글 전이. 토글 플래그 존재 검사 |
| `omarchy-hyprland-window-close-all` | SAFE | package | logout/reboot/shutdown 전이 |
| `omarchy-hyprland-window-gaps-toggle` | SAFE | package | 0.8.0 하이프랜드 토글. hyprland-toggle window-no-gaps 전이. toggles/window-no-gaps.lua 데이터 |
| `omarchy-hyprland-window-single-square-aspect-toggle` | SAFE | package | 0.8.0 하이프랜드 토글. hyprland-toggle 전이 + notification. toggles/single-window-aspect-ratio.lua |
| `omarchy-hyprland-window-transparency` | SAFE | package | 4.5.0. 창 투명도 toggle 조각 + `omarchy-theme-set-glass` |
| `omarchy-hyprland-workspace-layout-current` | SAFE | package | 4.5.0. 작업 공간 레이아웃 읽기. 바·dock·layout-toggle 이 부른다 |
| `omarchy-hyprland-workspace-layout-default` | SAFE | package | 4.5.0. 기본 레이아웃 읽기/쓰기. 쓰기는 `~/.local/state/omarchy/workspace-layouts` 와 `omarchy-restart-hyprctl` |
| `omarchy-hyprland-workspace-layout-toggle` | SAFE | package | 0.8.0 하이프랜드 토글. hyprctl keyword layout 폴백. 토글 helper 미사용이라 가장 깔끔 |
| `omarchy-i18n` | SAFE | package | 4.5.0. 헬퍼 문구를 `default/i18n/<언어>/cli.json` 에서 읽는다. 외부 의존은 jq 뿐 |
| `omarchy-icons-current` | SAFE | package | 4.6.2 verbatim stage. 현재 아이콘 세트 |
| `omarchy-icons-extras` | SAFE | package | 4.6.2 verbatim stage. 사용자 git 아이콘 세트 목록 |
| `omarchy-icons-install` | SAFE | package | 4.6.2 verbatim stage. git 아이콘 세트 설치 |
| `omarchy-icons-list` | SAFE | package | 4.6.2 verbatim stage. 아이콘 세트 목록 |
| `omarchy-icons-preview` | SAFE | package | 4.6.2 verbatim stage. 아이콘 세트 미리보기 |
| `omarchy-icons-remove` | SAFE | package | 4.6.2 verbatim stage. 사용자 아이콘 세트 삭제 |
| `omarchy-icons-set` | SAFE | package | 4.6.2 verbatim stage. 아이콘 세트 적용 |
| `omarchy-icons-switcher` | SAFE | package | 4.6.2 verbatim stage. 아이콘 세트 선택기 |
| `omarchy-icons-update` | SAFE | package | 4.6.2 verbatim stage. 사용자 아이콘 세트 갱신 |
| `omarchy-language` | SAFE | package | 4.5.0. 메뉴 Setup > Language. 이미 생성된 로케일의 언어로만 바뀐다 — `omarchy-locale-generate` 는 미스테이징(closure-exceptions.tsv) |
| `omarchy-launch-browser` | SAFE | package | M10 clipboard 전이 closure. xdg-utils + uwsm-app |
| `omarchy-launch-discord-community` | SAFE | package | 0.8.0 런처. cmd-present discord 가드 후 launch-webapp 전이 |
| `omarchy-launch-editor` | SAFE | package | M10 clipboard 전이 closure |
| `omarchy-launch-floating-terminal-with-presentation` | SAFE | package | v0.12.0. 메뉴의 audio restart/passwordless sudo/custom DNS 명령을 gum 프레젠테이션으로 감싸는 런처. restart-gum/show-logo/show-done 과 logo.txt 를 기능 단위로 함께 올린다 |
| `omarchy-launch-manual` | SAFE | package | 4.6.2 verbatim stage. 메뉴의 설명서 열기 |
| `omarchy-launch-versions` | SAFE | package | 4.6.2 verbatim stage. 앱 목록이 고른 앱의 패키지 버전을 보여 준다. `pacman -Qo` 읽기 전용 |
| `omarchy-launch-screensaver` | SAFE | package | 4.6.2. `cachy-omarchy-screensaver` 패키지의 `/usr/lib/omarchy-screensaver/omarchy-screensaver` 를 exec 한다 |
| `omarchy-launch-shell` | SAFE | package | 업스트림 verbatim. 셸 감독자(최대 5회/분 재기동) — autostart 와 `omarchy-restart-shell` 이 부른다(#11) |
| `omarchy-launch-terminal` | SAFE | package | 4.6.2 verbatim stage. 같은 작업 디렉터리에서 터미널 실행 |
| `omarchy-launch-tui` | SAFE | package | M10 clipboard 전이 closure |
| `omarchy-launch-webapp` | SAFE | package | 0.8.0 런처 keystone. .desktop Exec 추출 → uwsm-app --app=$url. omarchy-* 의존 0 |
| `omarchy-locale-session` | SAFE | package | 4.6.2 verbatim stage. omarchy-language 가 source 하는 로케일 함수 |
| `omarchy-menu` | SAFE | package | 0.8.0. 순수 IPC 래퍼 — omarchy-shell shell toggle/summon/hide/call 만 호출 |
| `omarchy-menu-clipboard` | SAFE | package | M10 clipboard. `shell toggle omarchy.clipboard` 얇은 프런트 |
| `omarchy-menu-emoji` | SAFE | package | M10 emojis. 선택 시 copy+type 1회, 취소 무부작용 |
| `omarchy-menu-emoji-insert` | SAFE | package | M10 emojis closure |
| `omarchy-menu-images` | SAFE | package | M9 테마 메뉴 UI 프론트. `omarchy-shell` IPC 만 부른다 |
| `omarchy-menu-keybindings` | ADAPTED | package | 패치 0003 적용 후 스테이징. SUPER+K 와 메뉴 Learn > Keybindings 가 부른다. 데이터 수집만 CachyOS 설정에 맞춘다 |
| `omarchy-menu-select` | SAFE | package | M4 키바인딩 UI + 메뉴 select mode. payload → `omarchy-shell shell summon omarchy.menu` |
| `omarchy-menu-timezone` | SAFE | package | 0.8.0. timedatectl list-timezones + menu-select + sudo set-timezone(대화형) |
| `omarchy-menu-tmux-keybindings` | SAFE | package | 0.8.0. tmux(opt) 바인딩 검색. config/tmux/tmux.conf 폴백 미출시지만 사용자 설정 없으면 exit 1 로 degrade |
| `omarchy-monitor-state` | SAFE | package | 바 monitor 위젯 (M8 Tier A). 첫 줄이 `omarchy-brightness-display` |
| `omarchy-network-band` | SAFE | package | 바 network 위젯 (M8 Tier A) |
| `omarchy-network-captive-portal` | SAFE | package | 4.5.0. 네트워크 패널의 로그인 창 열기. `omarchy-launch-webapp` 전이, tailscale 이 있으면 exit node 를 잠시 끈다 |
| `omarchy-network-status` | SAFE | package | 바 network 위젯 (M8 Tier A). 메뉴 `when` 가드로도 쓰임 |
| `omarchy-network-wifi` | SAFE | package | 4.6.2 verbatim stage. Wi-Fi 패널 |
| `omarchy-network-wifi-connected` | SAFE | package | 4.5.0. 메뉴 Wi-Fi QR 행의 when 가드 |
| `omarchy-notification-send` | SAFE | package | M8 Tier B 묶음. `omarchy-reminder` 와 `omarchy-theme-set` 이 부른다 (실측) |
| `omarchy-osd` | SAFE | package | M10 OSD. 직접 IPC 프런트, shell 실패는 non-zero 전파 |
| `omarchy-plugin-catalog` | SAFE | package | `omarchy-bar` 전이 |
| `omarchy-powerprofiles-list` | SAFE | package | 0.8.0. powerprofilesctl list 파싱 |
| `omarchy-powerprofiles-set` | SAFE | package | 0.8.0. busctl UPower OnBattery + 사용자 상태. powerprofiles-list 전이 |
| `omarchy-refresh-config` | SAFE | package | 0.8.0. $OMARCHY_PATH/config/* → ~/.config 복사 유틸. 파일 부재 시 exit 1 |
| `omarchy-refresh-dock` | SAFE | package | 4.6.2 verbatim stage. dock 설정 초기화(shell.json 백업) |
| `omarchy-region` | SAFE | package | 4.6.2 verbatim stage. 설치 리전 조회 |
| `omarchy-region-cn` | SAFE | package | 4.6.2 verbatim stage. 중국 리전 판별 가드 |
| `omarchy-region-global` | SAFE | package | 4.6.2 verbatim stage. 글로벌 리전 판별 가드 |
| `omarchy-reminder` | SAFE | package | M8 Tier B. user systemd timer + ${XDG_RUNTIME_DIR}/omarchy-reminders metadata 만 사용 |
| `omarchy-restart-audio` | SAFE | package | audio-tuning stale daemon drop-in 제거 경로. pipewire/wireplumber user 서비스. USB 복구는 `usbreset` 가드 |
| `omarchy-restart-bluetooth` | SAFE | package | 0.8.0. rfkill unblock/list bluetooth. Omarchy 의존 0 |
| `omarchy-restart-btop` | SAFE | package | M9 theme-set post 훅 |
| `omarchy-restart-gum` | SAFE | package | v0.12.0. 현재 테마의 gum 환경을 source 하는 프레젠테이션 전제. 외부 omarchy 의존 0 |
| `omarchy-restart-helix` | SAFE | package | M9 theme-set post 훅 |
| `omarchy-restart-hyprctl` | SAFE | package | M9 theme-set post 훅 |
| `omarchy-restart-opencode` | SAFE | package | M9 theme-set post 훅 |
| `omarchy-restart-terminal` | SAFE | package | M9 theme-set post 훅 — 새 팔레트 반영 |
| `omarchy-restart-trackpad` | SAFE | package | 0.8.0. i2c_hid_acpi 언바인드/바인드 + modprobe. 표준 sysfs/sudo |
| `omarchy-restart-wifi` | SAFE | package | 0.8.0. rfkill unblock wifi + nmcli radio. 표준 도구 |
| `omarchy-runs-hyprsunset` | SAFE | package | 4.6.2 verbatim stage. hyprsunset 실행 여부 |
| `omarchy-security-functions` | SAFE | package | 4.5.0. `omarchy-sudo-passwordless` 가 source 하는 함수 모음. 직접 실행하면 exit 64 |
| `omarchy-shell` | SAFE | package | 업스트림 verbatim. 셸 IPC 클라이언트 — compat shim 을 대체한다(#11) |
| `omarchy-shell-config` | SAFE | package | `omarchy-bar` 가 source 하는 설정 헬퍼 |
| `omarchy-show-done` | SAFE | package | v0.12.0. 프레젠테이션 명령 종료 뒤 gum spinner와 키 입력 대기. gum 은 hard depends |
| `omarchy-show-logo` | SAFE | package | v0.12.0. `$OMARCHY_PATH/logo.txt` 를 터미널에 출력. logo.txt 를 같은 업스트림 루트에 verbatim 설치 |
| `omarchy-sleep-disabled` | SAFE | package | 4.5.0. 메뉴 절전/최대 절전 행의 when 가드. 설정 파일 존재 여부만 본다 |
| `omarchy-state` | SAFE | package | reboot/shutdown 전이 |
| `omarchy-sudo-passwordless` | SAFE | package | 0.8.0. /etc/sudoers.d/99-omarchy-nopasswd-$USER 작성 + systemd-run 자동 만료. self-contained |
| `omarchy-system` | SAFE | package | 4.5.0. `logout`/`reboot`/`shutdown` 을 인자로 받는다(4.0.5 의 세 헬퍼를 대신함). osd/state/close-all 전이 |
| `omarchy-hyprland-session-locked` | SAFE | package | 4.5.0-7. 세션 잠금 판별. `omarchy-hyprland-session-lock-stranded` 만 부른다 |
| `omarchy-hyprland-session-lock-stranded` | ADAPTED | package | 패치 0009. 4.5.0-7. 고아 잠금 판별과 회수 준비(#20) |
| `omarchy-system-lock` | SAFE | package | 메뉴 `system.lock`. `omarchy-shell lock lock`. `omarchy-apply-lock` 이 만든 PAM 서비스가 있어야 실제로 잠긴다 |
| `omarchy-system-sleep-lock` | ADAPTED | package | 패치 0007. 위 감시가 절전 직전에 부른다. 다른 프로그램이 이미 잠갔으면 그대로 끝낸다. 셸에 잠금을 요청하고 secure 를 확인한다. 시간 안에 못 잠그면 절전은 진행되고 critical 알림을 남긴다 |
| `omarchy-system-sleep-monitor` | SAFE | package | `omarchy-sleep-lock.service` 가 부른다. logind 의 PrepareForSleep 을 기다리며 절전을 잠시 미루는 inhibitor 를 쥔다. root 불필요 |
| `omarchy-system-stats` | SAFE | package | 0.10.0. 바 monitor 위젯 구동 기계. /proc 읽기 + top(procps-ng)뿐, 외부 omarchy 의존 0 |
| `omarchy-system-wake` | SAFE | package | 0.11.0. idle 플러그인 종료 경로 + lock 플러그인 `runWake()` 가 부른다. 자체 체인은 brightness-display/brightness-keyboard/hyprland-monitor-clamshell(전부 staged) 셋뿐인 10줄 |
| `omarchy-theme-available` | SAFE | package | 4.6.2 verbatim stage. 테마가 이 기기에 제공되는지 |
| `omarchy-theme-bg-boot-intro` | SAFE | package | 4.5.0. 배경 인트로 영상. `owe` 가 없으면 아무 일도 하지 않는다 |
| `omarchy-theme-bg-cache` | SAFE | package | M9 배경 묶음 (theme-set 이 부름) |
| `omarchy-theme-bg-current` | SAFE | package | M9 배경 묶음 |
| `omarchy-theme-bg-generate` | SAFE | package | 4.6.2 verbatim stage. 테마 색으로 배경 생성 |
| `omarchy-theme-bg-next` | SAFE | package | M9 배경 묶음 |
| `omarchy-theme-bg-set` | SAFE | package | M9 배경 묶음 |
| `omarchy-theme-bg-switcher` | SAFE | package | M9 배경 묶음 |
| `omarchy-theme-color` | SAFE | package | M9 테마 코어 |
| `omarchy-theme-colors-from-alacritty` | SAFE | package | M9 theme-set 코어 체인 |
| `omarchy-theme-current` | SAFE | package | M9 테마 코어 |
| `omarchy-theme-extras` | SAFE | package | 4.0.1 verbatim stage. 메뉴 `update.themes` when 가드(사용자 설치 테마 존재 여부). action 은 기스테이징된 `omarchy-theme-update` |
| `omarchy-theme-icon-palette` | SAFE | package | 4.6.2 verbatim stage. 테마에서 아이콘 색 도출 |
| `omarchy-theme-install` | SAFE | package | 0.8.0. git clone + omarchy-theme-set. SPEC §44 Tier C 에서 회수 — channel/pkg 인프라 미사용 |
| `omarchy-theme-list` | SAFE | package | M9 테마 코어 |
| `omarchy-theme-osc` | SAFE | package | M9 테마 코어 |
| `omarchy-theme-refresh` | SAFE | package | 0.10.0. 현재 테마 재적용 9줄 래퍼. `omarchy-theme-set`(staged)만 호출하는 체인 깊이 1 |
| `omarchy-theme-remove` | SAFE | package | 0.8.0. ~/.config/omarchy/themes rm -rf + menu-select. SPEC §44 Tier C 에서 회수 |
| `omarchy-theme-set` | SAFE | package | M9 테마 코어. $OMARCHY_PATH/themes + default/themed 참조 |
| `omarchy-theme-set-claude` | SAFE | package | M9 앱별 테마 적용 |
| `omarchy-theme-set-fcitx5` | SAFE | package | 4.5.0 post 훅. 사용자 fcitx5 테마 디렉터리 `omarchy` 가 이미 있을 때만 동작 |
| `omarchy-theme-set-foot` | SAFE | package | M9 앱별 테마 적용 |
| `omarchy-theme-set-glass` | SAFE | package | 4.5.0. 현재 테마의 터미널·btop 설정에 투명 배경 블록을 넣고 뺀다. 켰을 때만 `~/.config/gtk-4.0/gtk.css` 도 고친다 |
| `omarchy-theme-set-gnome` | SAFE | package | M9 앱별 테마 적용 |
| `omarchy-theme-set-herdr-app` | SAFE | package | 4.6.2 verbatim stage. Herdr 앱 테마 동기화 |
| `omarchy-theme-set-hunk` | SAFE | package | 4.5.0 post 훅. hunk 가 실행 중일 때만 SIGWINCH 를 보낸다 |
| `omarchy-theme-set-icons` | SAFE | package | 4.6.2 verbatim stage. 아이콘을 테마 색으로 그리기 |
| `omarchy-theme-set-obsidian` | SAFE | package | M9 앱별 테마 적용 |
| `omarchy-theme-set-pi` | SAFE | package | M9 앱별 테마 적용 |
| `omarchy-theme-set-qt` | SAFE | package | 4.6.2 verbatim stage. Qt 앱 아이콘 테마 |
| `omarchy-theme-set-t3code` | SAFE | package | 4.0.3 신규 post 훅. `~/.t3/userdata/themes/omarchy.json` 에 팔레트 원자적 복사, T3 Code 상태 디렉터리 부재 시 exit 0 — 자체완결이라 Tier B 로 스테이징 |
| `omarchy-theme-set-templates` | SAFE | package | M9 theme-set 코어 체인 |
| `omarchy-theme-set-tmux` | SAFE | package | M9 앱별 테마 적용 |
| `omarchy-theme-set-vscode` | SAFE | package | M9 앱별 테마 적용 |
| `omarchy-theme-switcher` | SAFE | package | M9 테마 전환 UI |
| `omarchy-theme-update` | SAFE | package | 0.8.0. 사용자 테마 git 디르 git pull. SPEC §44 Tier C 에서 회수 |
| `omarchy-toggle` | SAFE | package | 0.8.0 토글 디스패처. ~/.local/state/omarchy/toggles/$FLAG 파일 플립. toggle-enabled 과 동일 티어 |
| `omarchy-toggle-animations` | SAFE | package | 4.5.0. `omarchy-hyprland-toggle no-animations` 프런트 |
| `omarchy-toggle-bar` | SAFE | package | 0.8.0. omarchy-toggle bar-off 전이. 바 플러그인이 플래그 읽음 |
| `omarchy-toggle-enabled` | SAFE | package | `theme-set-vscode` 의 skip 토글 게이트. 사용자 상태 존재만 읽는 1행 테스트 (RUNTIME_STARTUP §18.6) |
| `omarchy-toggle-idle` | SAFE | package | 0.8.0. ~/.local/state/omarchy/indicators/stay-awake 토글. 외부 의존 0 |
| `omarchy-toggle-input-device` | SAFE | package | touchpad/touchscreen 토글 실체. `hyprctl eval` 즉시 적용. hypr toggles lua 지속은 CachyOS 에서 best-effort |
| `omarchy-toggle-nightlight` | SAFE | package | 0.8.0. hyprsunset 온도 토글 + uwsm-app 기동 보장 + shell IPC |
| `omarchy-toggle-notification-silencing` | SAFE | package | 0.8.0. omarchy-shell notifications toggleDnd 2행 IPC |
| `omarchy-toggle-screensaver` | SAFE | package | 0.8.0. omarchy-toggle screensaver-off 전이. 잠금 플러그인이 플래그 읽음 |
| `omarchy-toggle-touchpad` | SAFE | package | `omarchy-toggle-input-device touchpad` 프런트. 메뉴 Hardware > Touchpad |
| `omarchy-toggle-touchscreen` | SAFE | package | `omarchy-toggle-input-device touchscreen` 프런트. 메뉴 Hardware > Touchscreen |
| `omarchy-tray-context-menu` | SAFE | package | 4.6.2 verbatim stage. 트레이 항목 컨텍스트 메뉴 |
| `omarchy-tui-install` | SAFE | package | 0.8.0. ~/.local/share/applications TUI .desktop 작성. gum/curl/gtk-update-icon-cache |
| `omarchy-tui-remove` | SAFE | package | 0.8.0. xdg-terminal-exec TUI .desktop 스캔/삭제. menu-select 전이 |
| `omarchy-update-time` | SAFE | package | 0.8.0. sudo systemctl restart systemd-timesyncd |
| `omarchy-weather-location` | SAFE | package | 0.10.0. 바 weather 위젯 위치. 외부 omarchy 의존 0. 저장된 위치가 없으면 geo.omarchy.org 로 IP 기반 도시명 조회하고(4.5.0) **파일에 쓰지 않는다**. `--set` 만 `~/.local/state/omarchy/settings/weather.json` 에 기록 |
| `omarchy-weather-status` | SAFE | package | 0.10.0. 바 weather 위젯 헬퍼. `omarchy-weather-location`(staged)만 호출. wttr.in 실 외부 요청. 패널 QML 은 별도로 Open-Meteo forecast/geocoding 도 친다 |
| `omarchy-webapp-install` | SAFE | package | 0.8.0. ~/.local/share/applications webapp .desktop + 아이콘. launch-webapp 가 Exec |
| `omarchy-webapp-remove` | SAFE | package | 0.8.0. launch-webapp Exec .desktop 스캔/삭제. menu-select + update-desktop-database |
| `omarchy-webapp-window-class` | SAFE | package | 4.5.0. 웹앱 URL 의 창 클래스를 계산하는 순수 bash. webapp-install 전이 |
| `omarchy-file-select` | SAFE | package | xdg-desktop-portal 파일 선택기(python-gobject). menu-share 가 부른다 |
| `omarchy-menu-share` | SAFE | package | LocalSend 로 클립보드·파일·폴더 공유. localsend(opt) 가 없으면 메뉴 행이 숨는다 |
| `omarchy-transcode` | SAFE | package | 사진·동영상 변환. imagemagick/ffmpeg(opt) |
| `omarchy-menu-file` | SAFE | package | transcode 의 파일 고르기 메뉴 |
| `omarchy-menu-plugin` | SAFE | package | 메뉴 setup.plugin.* 의 플러그인 고르기 |
| `omarchy-plugin-add` | SAFE | package | git 저장소에서 셸 플러그인을 확인 후 `~/.config/omarchy/plugins` 에 받는다 |
| `omarchy-plugin-remove` | SAFE | package | 사용자 플러그인 삭제(확인 후) |
| `omarchy-plugin-update` | SAFE | package | git 플러그인 갱신(diff 확인 후). git-delta(opt) |
| `omarchy-plugin-enable` | SAFE | package | 셸 IPC 로 켠다 |
| `omarchy-plugin-disable` | SAFE | package | 셸 IPC 로 끈다 |
| `omarchy-plugin-clone` | SAFE | package | first-party 플러그인을 사용자 폴더로 복제. ripgrep |
| `omarchy-plugin-list` | SAFE | package | 설치된 플러그인 목록 |
| `omarchy-plugin-validate` | SAFE | package | manifest 검사 |
<!-- STAGED_AUDIT_END -->

---

## 메뉴 노출 전수 (M3)

출처: 핀된 `default/omarchy/omarchy-menu.jsonc` 의 `action`/`when`/`checked` 와
`shell/plugins/menu/Menu.qml` 하드코딩 `omarchy-*` (fonts/powerprofiles provider).
앱 목록(`provider: apps`)은 데스크톱 엔트리이지 `omarchy-*`가 아니다 — R06.

전수는 `\bomarchy-[a-z0-9-]+\b` 토큰 추출이라, 메뉴 action
`omarchy-bar position top` / `omarchy-bar transparent toggle` 의 첫 단어가
명령 이름으로 잡힌다. 그 행은 업스트림 바 설정 헬퍼(`bin/omarchy-bar`,
공개 경로 `omarchy bar`)의 분류다. `hyprctl layers` 의 layer-shell
네임스페이스 `omarchy-bar` 는 실행 가능한 명령이 아니며 이 표의 대상이
아니다. 가시성 토글은 `omarchy-toggle-bar` 다.

### 비활성 경로

REIMPLEMENT 아님. 업스트림 JSONC를 패치하거나 행을 지우지 않는다.

1. **바이너리 부재** — 공식 `omarchy`/`omarchy-settings` `bin/`을 `/usr/bin`에
   설치하지 않는다. 메뉴 `runAction`은 `Util.execDetached`라 없는 명령은
   실패하고 셸은 유지된다.
2. **`when`/`checked` 가드** — `omarchy-cmd-present` / `omarchy-hw-*` /
   `omarchy-pkg-present` 가 없으면 조건이 실패해 해당 행이 숨겨진다.
3. **M5** — 사용자 메뉴 오버레이 또는 `cachy-omarchy-init`가 위험 항목을
   더 숨길 수 있다. M3는 패치 수 0을 유지한다.

표준 명령(`systemctl suspend|hibernate`, `hyprpicker`, `passwd`)은 SAFE이며
`omarchy-*`가 아니라 이 표에 없다. `uwsm-app`은 uwsm 패키지 소유 실제
바이너리다(구 Task 3 WRAPPER shim 은 삭제됨).

<!-- MENU_AUDIT_BEGIN -->
| command | class | action | note |
| --- | --- | --- | --- |
| `omarchy-apply-bluetooth-privacy` | DISABLED | disable | 4.6.2: root 로 시스템 설정(/etc, PAM, 호스트 이름)을 바꾼다. 시스템 구성은 사용자가 CachyOS 방식으로 한다 |
| `omarchy-bar` | SAFE | package | 업스트림 `bin/omarchy-bar` (`omarchy bar`). 메뉴 `style.bar` position/transparent. 전이 `omarchy-shell-config` + `omarchy-plugin-catalog`. layer-shell 네임스페이스 `omarchy-bar` 와 동명·별개. 가시성 토글은 `omarchy-toggle-bar` |
| `omarchy-battery-low` | SAFE | package | v0.9. battery 플러그인(기본 활성)이 10% 이하에서 부른다. 체인은 omarchy-notification-send + omarchy-hook 뿐이라 verbatim. 메뉴에는 없다 |
| `omarchy-boot-backend` | DISABLED | disable | 4.6.2: 부트로더·스냅샷·초기 프로비저닝은 Omarchy 설치본 전제이며 CachyOS 부팅 구성을 바꾸지 않는다 |
| `omarchy-boot-secure` | DISABLED | disable | 4.6.2: 스테이징하지 않는다. 바이너리 미설치 |
| `omarchy-boot-switch` | DISABLED | disable | 4.6.2: 부트로더·스냅샷·초기 프로비저닝은 Omarchy 설치본 전제이며 CachyOS 부팅 구성을 바꾸지 않는다 |
| `omarchy-boot-sync` | DISABLED | disable | 4.6.2: 스테이징하지 않는다. 바이너리 미설치 |
| `omarchy-branding-about` | DISABLED | disable | 테마/plymouth/브랜딩. settings 패키지 가정 |
| `omarchy-branding-screensaver` | DISABLED | disable | 테마/plymouth/브랜딩. settings 패키지 가정 |
| `omarchy-capture-qr` | SAFE | package | 0.8.0 verbatim stage. hyprpicker/slurp/grim + zbarimg(opt) |
| `omarchy-capture-screenrecording` | SAFE | package | 0.8.0 verbatim stage. capture-region/-webcam-* 전이. gpu-screen-recorder 등 opt |
| `omarchy-capture-screenrecording-with-webcam` | SAFE | package | 0.8.0 verbatim stage. capture-webcam-list + capture-screenrecording 프런트 |
| `omarchy-capture-screenshot` | SAFE | package | 0.8.0 verbatim stage. 4.5.0 부터 `omasnap`(AUR `omasnap-bin`) 전제, 폴백 없음 |
| `omarchy-capture-text` | SAFE | package | 0.8.0 verbatim stage. slurp/grim + tesseract(opt) 부재 시 exit 1 |
| `omarchy-channel-current` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치. `tests/data/closure-exceptions.tsv` 등록(v0.9, milestone=never — omarchy/omarchy-settings pacman 패키지 자체를 취하지 않는 경계 결정) |
| `omarchy-channel-set` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-cmd-present` | SAFE | package | `command -v` 루프뿐인 가드. M9·M10 체인과 메뉴 `when` 이 함께 쓰므로 스테이징한다 (스테이징 전수 참조) |
| `omarchy-default-agent` | DISABLED | disable | AI 코딩 에이전트 런처(omarchy-agent) 의 짝. 무인 승인-우회 실행이라는 새 기능 표면이라 v0.9 감사 인프라 마일스톤엔 얹지 않는다 — "공식 omarchy 전체 OS 가정"이 아니라 새 기능 스코프 보류(`tests/data/closure-exceptions.tsv`, v0.9, 추적 backlog) |
| `omarchy-default-browser` | SAFE | package | 0.8.0 verbatim stage. xdg-settings default-web-browser |
| `omarchy-default-dictation` | DISABLED | disable | 4.5.0 신규. 받아쓰기 기능 미채택(closure-exceptions.tsv, backlog) |
| `omarchy-default-editor` | SAFE | package | 0.8.0 verbatim stage. ~/.local/state/omarchy/defaults/editor 사용자 상태 |
| `omarchy-default-terminal` | SAFE | package | 0.8.0 verbatim stage. xdg-terminal-exec + xdg-terminals.list |
| `omarchy-device-gpu-hybrid` | DISABLED | disable | 4.6.2: 패키지 설치·삭제는 CachyOS 의 pacman/paru 가 소유한다 |
| `omarchy-device-touchpad` | SAFE | package | 4.6.2 verbatim stage. 터치패드 켜기/끄기 |
| `omarchy-device-touchscreen` | SAFE | package | 4.6.2 verbatim stage. 터치스크린 켜기/끄기 |
| `omarchy-dns` | SAFE | package | 0.8.0 verbatim stage. nmcli/systemctl/resolved. Omarchy 의존 0 |
| `omarchy-dock` | SAFE | package | 4.5.0. dock 위치·자동 숨김·고정 앱. `omarchy-shell-config` 로 사용자 shell.json 만 고친다 |
| `omarchy-drive-password` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-emacs` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-font-current` | SAFE | package | 0.8.0 verbatim stage. fc-match |
| `omarchy-font-list` | SAFE | package | 0.8.0 verbatim stage. fc-list |
| `omarchy-font-set` | DISABLED | disable | 터미널 설정 파일(alacritty/kitty/ghostty/foot) 을 직접 sed 로 고쳐 쓰는 헬퍼. `omarchy-display-text-size` 와 같은 패턴이라 짝으로 묶어 검토한다. `tests/data/closure-exceptions.tsv` 등록(v0.9, 추적 backlog) — "공식 omarchy 전체 OS 가정" 은 이 행에 붙어 있던 낡은 문구였다 |
| `omarchy-games-retro-install` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-games-vibes-install` | DISABLED | disable | 4.6.2: Game Vibes 게임 설치 관리 기능을 싣지 않는다 |
| `omarchy-games-vibes-remove` | DISABLED | disable | 4.6.2: Game Vibes 게임 설치 관리 기능을 싣지 않는다 |
| `omarchy-games-vibes-update` | DISABLED | disable | 4.6.2: Game Vibes 게임 설치 관리 기능을 싣지 않는다 |
| `omarchy-hibernation-available` | SAFE | package | 0.8.0 verbatim stage. /proc/swaps·/sys 읽기 전용 프로브. omarchy_resume.conf 부재 시 exit 1 로 행 숨김(기능 caveat: CachyOS resume 이 다른 경로면 행이 계속 숨음) |
| `omarchy-hw-aarch64-apple` | DISABLED | disable | 4.5.0 신규. `setup.direct-boot` 의 when 가드. 부정형이라 행은 보이지만 action 은 전부터 미스테이징이다 |
| `omarchy-hw-dell-xps-haptic-touchpad` | SAFE | package | 0.8.0 verbatim stage. omarchy-hw-match + /sys/bus/i2c. 행 action 은 cmd-present dell-xps-touchpad-haptics opt-in |
| `omarchy-hw-fingerprint` | DISABLED | disable | when/checked 가드. 바이너리 없으면 행이 숨겨짐 |
| `omarchy-hw-hybrid-gpu` | DISABLED | disable | when/checked 가드. 바이너리 없으면 행이 숨겨짐 |
| `omarchy-hw-laptop` | SAFE | package | 0.8.0 verbatim stage. /proc/acpi + DMI sysfs. laptop-display/mirror 행 action 은 monitor-internal 스크립트(스테이징됨) — cascade 정합 |
| `omarchy-hw-touchpad` | SAFE | package | `hyprctl devices -j` 읽기. 메뉴 Hardware > Touchpad `when` |
| `omarchy-hw-touchscreen` | SAFE | package | `hyprctl devices -j` 읽기. 메뉴 Hardware > Touchscreen `when` |
| `omarchy-hw-webcam` | SAFE | package | 0.8.0 verbatim stage. capture-webcam-list 전이. 행 action 은 capture-screenrecording-with-webcam(스테이징됨) |
| `omarchy-hw-x86` | DISABLED | disable | 4.5.0 신규. install 행의 when 가드. 바이너리 없으면 행이 숨겨진다 |
| `omarchy-hyprland-animations-off` | SAFE | package | 4.6.2 verbatim stage. 애니메이션 꺼짐 판별 |
| `omarchy-hyprland-corners` | SAFE | package | 4.5.0. 창 모서리 toggle 조각을 상태 디렉터리에 복사하고 Hyprland 를 다시 읽는다 |
| `omarchy-hyprland-monitor-internal` | SAFE | package | 0.8.0 verbatim stage. hyprland-toggle + monitor-laptop/-external-active 전이. toggles/*.lua 데이터 함께 ship |
| `omarchy-hyprland-monitor-internal-mirror` | SAFE | package | 0.8.0 verbatim stage. 동일 hyprland-toggle/monitor 전이 체인 |
| `omarchy-hyprland-toggle-enabled` | SAFE | package | 4.5.0 메뉴의 when 가드가 직접 부른다. 토글 플래그 존재 검사 |
| `omarchy-hyprland-window-gaps-toggle` | SAFE | package | 0.8.0 verbatim stage. hyprland-toggle window-no-gaps 전이 + toggles/window-no-gaps.lua |
| `omarchy-hyprland-window-single-square-aspect-toggle` | SAFE | package | 0.8.0 verbatim stage. hyprland-toggle 전이 + toggles/single-window-aspect-ratio.lua |
| `omarchy-hyprland-window-transparency` | SAFE | package | 4.5.0. 창 투명도 toggle 조각 + `omarchy-theme-set-glass` |
| `omarchy-hyprland-workspace-layout-current` | SAFE | package | 4.5.0. 작업 공간 레이아웃 읽기. 바·dock·layout-toggle 이 부른다 |
| `omarchy-hyprland-workspace-layout-default` | SAFE | package | 4.5.0. 기본 레이아웃 읽기/쓰기. 쓰기는 `~/.local/state/omarchy/workspace-layouts` 와 `omarchy-restart-hyprctl` |
| `omarchy-hyprland-workspace-layout-toggle` | SAFE | package | 0.8.0 verbatim stage. hyprctl keyword layout 폴백. 토글 helper 미사용 |
| `omarchy-icons-extras` | SAFE | package | 4.6.2 verbatim stage. 사용자 git 아이콘 세트 목록 |
| `omarchy-icons-install` | SAFE | package | 4.6.2 verbatim stage. git 아이콘 세트 설치 |
| `omarchy-icons-remove` | SAFE | package | 4.6.2 verbatim stage. 사용자 아이콘 세트 삭제 |
| `omarchy-icons-set` | SAFE | package | 4.6.2 verbatim stage. 아이콘 세트 적용 |
| `omarchy-icons-switcher` | SAFE | package | 4.6.2 verbatim stage. 아이콘 세트 선택기 |
| `omarchy-icons-update` | SAFE | package | 4.6.2 verbatim stage. 사용자 아이콘 세트 갱신 |
| `omarchy-install-ai-chatgpt` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-ai-claude` | DISABLED | disable | 4.5.0 신규. 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-ai-cli` | DISABLED | disable | 4.6.2: 에이전트 CLI 의 설치·계정·지침·런처 관리. 에이전트 설치 체인(패키지·root)을 올리지 않는 경계와 같다 |
| `omarchy-install-ai-herdr` | DISABLED | disable | 4.6.2: 에이전트 CLI 의 설치·계정·지침·런처 관리. 에이전트 설치 체인(패키지·root)을 올리지 않는 경계와 같다 |
| `omarchy-install-ai-hermes` | DISABLED | disable | 4.0.3 신규(install.ai.hermes). 패키지/설치 경로 — AUR `hermes-desktop` 설치 + `omarchy-install-hermes-cli` 전이. 바이너리 부재 → 메뉴 행이 127 로 degrade |
| `omarchy-install-ai-openclaw` | DISABLED | disable | 4.0.3 신규(install.ai.openclaw). 패키지/설치 경로. `omarchy-install-openclaw-cli`·`omarchy-openclaw-onboard` 체인까지 함께 미스테이징 |
| `omarchy-install-ai-t3-code` | DISABLED | disable | 4.0.3 신규(install.ai.t3-code). 패키지/설치 경로(`t3code-bin` AUR). 테마 쪽 짝인 `omarchy-theme-set-t3code` 는 자체완결이라 별도로 스테이징한다 |
| `omarchy-install-and-launch` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-app` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-browser` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-chromium-google-account` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-cli-basecamp` | DISABLED | disable | 4.6.2: 패키지 설치·삭제는 CachyOS 의 pacman/paru 가 소유한다 |
| `omarchy-install-cli-hey` | DISABLED | disable | 4.6.2: 패키지 설치·삭제는 CachyOS 의 pacman/paru 가 소유한다 |
| `omarchy-install-dev-env` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-docker-dbs` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-editor-emacs` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-editor-helix` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-editor-vscode` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-editor-zed` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-font` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-gaming-battlenet` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-gaming-epic` | DISABLED | disable | 4.6.2: 패키지 설치·삭제는 CachyOS 의 pacman/paru 가 소유한다 |
| `omarchy-install-gaming-geforce-now` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-gaming-heroic` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-gaming-lutris` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-gaming-retroarch` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-gaming-steam` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-gaming-tools` | DISABLED | disable | 4.6.2: 패키지 설치·삭제는 CachyOS 의 pacman/paru 가 소유한다 |
| `omarchy-install-gaming-xbox-cloud` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-gaming-xbox-controllers` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-preinstalls` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-service-1password` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-service-dropbox` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-service-microsoft` | DISABLED | disable | 4.5.0 신규. 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-service-nordvpn` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-service-once` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-service-signal` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-service-spotify` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-service-tailscale` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-install-terminal` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-kernel` | DISABLED | disable | 4.5.0 신규. Limine 설정을 root 로 고친다 — CachyOS 소유(closure-exceptions.tsv, never) |
| `omarchy-language` | SAFE | package | 4.5.0. 메뉴 Setup > Language. 이미 생성된 로케일의 언어로만 바뀐다 — `omarchy-locale-generate` 는 미스테이징(closure-exceptions.tsv) |
| `omarchy-launch-about` | DISABLED | disable | 공식 런처/웹앱/플로팅 터미널 |
| `omarchy-launch-discord-community` | SAFE | package | 0.8.0 verbatim stage. cmd-present discord 후 launch-webapp 전이 |
| `omarchy-launch-editor` | SAFE | package | 4.6.2 |
| `omarchy-launch-floating-terminal-with-presentation` | SAFE | package | v0.12.0. gum 프레젠테이션 레이어(`omarchy-restart-gum`/`-show-logo`/`-show-done`)와 logo.txt를 기능 단위로 함께 스테이징해 audio restart/passwordless sudo/custom DNS 메뉴 행을 닫았다 |
| `omarchy-launch-manual` | SAFE | package | 4.6.2 verbatim stage. 메뉴의 설명서 열기 |
| `omarchy-launch-screensaver` | SAFE | package | 4.6.2. `cachy-omarchy-screensaver` 패키지의 `/usr/lib/omarchy-screensaver/omarchy-screensaver` 를 exec 한다 |
| `omarchy-launch-webapp` | SAFE | package | 0.8.0 verbatim stage. .desktop Exec 추출 → uwsm-app --app=$url. keystone |
| `omarchy-menu` | SAFE | package | 0.8.0 verbatim stage. 순수 IPC 래퍼 — omarchy-shell toggle/summon/hide/call |
| `omarchy-menu-emoji` | SAFE | package | M10: verbatim stage (`shell toggle omarchy.emojis`) + `omarchy-menu-emoji-insert` closure. wtype/wl-copy 는 hard depends |
| `omarchy-menu-herdr-keybindings` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-menu-keybindings` | ADAPTED | package | 패치 0003. SUPER+K 와 메뉴 Learn > Keybindings 행이 같은 패치된 업스트림 헬퍼(0003)를 부른다 |
| `omarchy-menu-plugin` | SAFE | package | 메뉴 setup.plugin.* 의 플러그인 고르기 |
| `omarchy-menu-region-formats` | DISABLED | disable | 4.6.2: 날짜·숫자 형식(LC_*)을 고른다. 목록이 생성되지 않은 로케일까지 보여 주는데 로케일을 만드는 헬퍼(`omarchy-locale-generate`)를 올리지 않아 대부분 실패한다 — 올리려면 패치 0006 같은 거르기가 먼저다. 메뉴 Setup > Region > Formats 행에는 when 가드가 없어 그대로 보이고, 눌러도 아무 일도 하지 않는다 |
| `omarchy-menu-share` | SAFE | package | LocalSend 로 클립보드·파일·폴더 공유. localsend(opt) 가 없으면 메뉴 행이 숨는다 |
| `omarchy-menu-timezone` | SAFE | package | 0.8.0 verbatim stage. timedatectl + menu-select + 대화형 sudo set-timezone |
| `omarchy-menu-tmux-keybindings` | SAFE | package | 0.8.0 verbatim stage. tmux(opt) 바인딩 검색. config/tmux 폴백 미출시지만 exit 1 로 degrade |
| `omarchy-network-status` | SAFE | package | 바 network 위젯 (M8 Tier A). 메뉴 `when` 가드로도 쓰인다 |
| `omarchy-network-wifi-connected` | SAFE | package | 4.5.0. 메뉴 Wi-Fi QR 행의 when 가드 |
| `omarchy-pkg-add-curated` | DISABLED | disable | 4.6.2: 패키지 설치·삭제는 CachyOS 의 pacman/paru 가 소유한다 |
| `omarchy-pkg-aur-install` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-pkg-drop` | DISABLED | disable | 4.6.2: 패키지 설치·삭제는 CachyOS 의 pacman/paru 가 소유한다 |
| `omarchy-pkg-install` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-pkg-present` | DISABLED | disable | pacman -Q 루프 자체는 동작하나, 가드 통과 시 미스테이지드 omarchy-pkg-install/-remove 행이 드러나 cascade 실패 — omarchy-hw-laptop 반증과 동일 패턴이라 올리지 않는다 |
| `omarchy-pkg-remove` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-plugin-add` | SAFE | package | git 저장소에서 셸 플러그인을 확인 후 `~/.config/omarchy/plugins` 에 받는다 |
| `omarchy-plymouth-reset` | DISABLED | disable | 테마/plymouth/브랜딩. settings 패키지 가정 |
| `omarchy-plymouth-set-by-theme` | DISABLED | disable | 테마/plymouth/브랜딩. settings 패키지 가정 |
| `omarchy-plymouth-switcher` | DISABLED | disable | 테마/plymouth/브랜딩. settings 패키지 가정 |
| `omarchy-powerprofiles-list` | SAFE | package | 0.8.0 verbatim stage. powerprofilesctl list 파싱 |
| `omarchy-powerprofiles-set` | SAFE | package | 0.8.0 verbatim stage. busctl UPower + 사용자 상태. powerprofiles-list 전이 |
| `omarchy-refresh-dock` | SAFE | package | 4.6.2 verbatim stage. dock 설정 초기화(shell.json 백업) |
| `omarchy-refresh-hyprland` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-refresh-hyprsunset` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-refresh-plymouth` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-refresh-shell` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-refresh-tmux` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-region` | SAFE | package | 4.6.2 verbatim stage. 설치 리전 조회 |
| `omarchy-region-cn` | SAFE | package | 4.6.2 verbatim stage. 중국 리전 판별 가드 |
| `omarchy-region-global` | SAFE | package | 4.6.2 verbatim stage. 글로벌 리전 판별 가드 |
| `omarchy-region-set` | DISABLED | disable | 4.6.2: 리전 변경은 Omarchy 채널·저장소를 갈아 끼운다(읽기 전용 region 판별만 올린다) |
| `omarchy-reminder` | SAFE | package | M8 부터 stage. user systemd timer + `${XDG_RUNTIME_DIR:-/tmp}/omarchy-reminders` metadata 만 사용 (M10 계약 고정) |
| `omarchy-remove-ai-amp` | DISABLED | disable | 4.5.0 신규. 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-ai-antigravity` | DISABLED | disable | 4.6.2: 에이전트 CLI 의 설치·계정·지침·런처 관리. 에이전트 설치 체인(패키지·root)을 올리지 않는 경계와 같다 |
| `omarchy-remove-ai-chatgpt` | DISABLED | disable | 4.5.0 신규. 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-ai-claude` | DISABLED | disable | 4.5.0 신규. 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-ai-cli` | DISABLED | disable | 4.6.2: 에이전트 CLI 의 설치·계정·지침·런처 관리. 에이전트 설치 체인(패키지·root)을 올리지 않는 경계와 같다 |
| `omarchy-remove-ai-grok-bot` | DISABLED | disable | 4.5.0 신규. 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-ai-hermes` | DISABLED | disable | 4.0.3 신규(remove.ai.hermes). install 쌍의 해제 경로. 바이너리 부재 = 행 숨김/degrade |
| `omarchy-remove-ai-lm-studio` | DISABLED | disable | 4.5.0 신규. 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-ai-ollama` | DISABLED | disable | 4.5.0 신규. 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-ai-openclaw` | DISABLED | disable | 4.0.3 신규(remove.ai.openclaw). install 쌍의 해제 경로 |
| `omarchy-remove-ai-perplexity` | DISABLED | disable | 4.0.3 신규(remove.ai.perplexity). install 행은 `omarchy-install-and-launch`(이미 DISABLED) 를 쓰므로 해제 쪽만 새 이름이다 |
| `omarchy-remove-ai-t3-code` | DISABLED | disable | 4.0.3 신규(remove.ai.t3-code). install 쌍의 해제 경로 |
| `omarchy-remove-browser` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-dev-env` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-dictation-hex` | DISABLED | disable | 4.6.2: 패키지 설치·삭제는 CachyOS 의 pacman/paru 가 소유한다 |
| `omarchy-remove-dictation-superwhisper` | DISABLED | disable | 4.5.0 신규. 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-dictation-voxtype` | DISABLED | disable | 4.5.0 신규. 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-gaming-battlenet` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-gaming-epic` | DISABLED | disable | 4.6.2: 패키지 설치·삭제는 CachyOS 의 pacman/paru 가 소유한다 |
| `omarchy-remove-gaming-geforce-now` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-gaming-heroic` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-gaming-lutris` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-gaming-minecraft` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-gaming-moonlight` | DISABLED | disable | 4.6.2: 패키지 설치·삭제는 CachyOS 의 pacman/paru 가 소유한다 |
| `omarchy-remove-gaming-retroarch` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-gaming-steam` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-gaming-tools` | DISABLED | disable | 4.6.2: 패키지 설치·삭제는 CachyOS 의 pacman/paru 가 소유한다 |
| `omarchy-remove-gaming-xbox-cloud` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-gaming-xbox-controllers` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-preinstalls` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-security-fido2` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-security-fingerprint` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-security-sshd` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-security-sudoless-docker` | DISABLED | disable | 4.0.1 신규(setup.security.sudoless-docker 행의 해제 쌍). docker 그룹 = root-equivalent 셀프토글 표면이라 스테이징하지 않는다(사용자 확인). 바이너리 부재 → when 가드 `omarchy-sudo-docker --configured` 가 거짓이라 행이 숨는 fail-safe. 전이로 `omarchy-update-restart`(미스테이징 체인)까지 당겨와 그 경로도 함께 막힌다 |
| `omarchy-remove-service-1password` | DISABLED | disable | 4.5.0 신규. 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-service-dropbox` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-service-microsoft` | DISABLED | disable | 4.5.0 신규. 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-service-ssh-agent` | DISABLED | disable | 4.5.0 신규. 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-remove-service-tailscale` | DISABLED | disable | 패키지/설치 경로. 공식 omarchy 가정 |
| `omarchy-restart-audio` | SAFE | package | audio-tuning 전이. v0.12.0에서 `omarchy-launch-floating-terminal-with-presentation` 프레젠테이션 체인까지 스테이징해 `update.hardware.audio` 메뉴 행의 실행 결손을 닫았다 |
| `omarchy-restart-bluetooth` | SAFE | package | 0.8.0 verbatim stage. rfkill unblock/list bluetooth |
| `omarchy-restart-browser` | DISABLED | disable | 4.6.2: omarchy-browser 사전 기동 유닛을 싣지 않는다 |
| `omarchy-restart-hyprsunset` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-restart-shell` | ADAPTED | wrapper | compat 적응 카피(`overlay/compat/bin/omarchy-restart-shell`)가 락 조회·종료 대기·재기동을 직접 구현한다(PR #18에서 실행 명령 통합). 원본도 셸이 잠금을 쥐고 있으면 거부하지만, 셸이 답하지 않으면 그대로 재시작한다. 셸이 쥐지 않은 잠금이면 재시작 뒤 잠금을 요청하는데, hyprlock 이 쥔 잠금이면 셸이 거부당해 죽는다(`RUNTIME_STARTUP.md` §22.4). 우리는 상태를 모르면 거부하고, 잠금을 요청하지 않는다. 그래서 verbatim 이 아니라 락 인지 재시작 프런트로 대체한다. `tests/data/closure-exceptions.tsv` 예외 행 회수 |
| `omarchy-restart-trackpad` | SAFE | package | 0.8.0 verbatim stage. i2c_hid_acpi 언바인드/바인드 + modprobe |
| `omarchy-restart-wifi` | SAFE | package | 0.8.0 verbatim stage. rfkill + nmcli radio |
| `omarchy-restart-xcompose` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-setup-direct-boot` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-setup-git` | DISABLED | disable | 4.5.0 신규. 공식 omarchy 설정 경로 |
| `omarchy-setup-hostname` | DISABLED | disable | 4.6.2: root 로 시스템 설정(/etc, PAM, 호스트 이름)을 바꾼다. 시스템 구성은 사용자가 CachyOS 방식으로 한다 |
| `omarchy-setup-input` | DISABLED | disable | 4.5.0 신규. 패키지 설치 + `omarchy-fcitx5.service` 재시작 전제 — 올리면 사용자의 fcitx5 가 꺼진다 |
| `omarchy-setup-keyboard` | DISABLED | disable | 4.5.0 신규. `~/.config/omarchy/keyboard-layouts` 를 쓰지만 그것을 읽는 업스트림 hypr 설정을 배포하지 않는다 |
| `omarchy-setup-security-fido2` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-setup-security-fingerprint` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-setup-security-passwordless-login` | DISABLED | disable | 4.6.2: root 로 시스템 설정(/etc, PAM, 호스트 이름)을 바꾼다. 시스템 구성은 사용자가 CachyOS 방식으로 한다 |
| `omarchy-setup-security-secure-boot` | DISABLED | disable | 4.6.2: root 로 시스템 설정(/etc, PAM, 호스트 이름)을 바꾼다. 시스템 구성은 사용자가 CachyOS 방식으로 한다 |
| `omarchy-setup-security-ssh-agent` | DISABLED | disable | 4.5.0 신규. 공식 omarchy 설정 경로 |
| `omarchy-setup-security-sshd` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-setup-security-sudoless-docker` | DISABLED | disable | 4.0.1 신규(메뉴 setup.security.sudoless-docker). docker 그룹 추가는 root-equivalent 권한 상승이라 이 오버레이가 조용히 노출하지 않는다(사용자 확인 `omarchy-setup` 계열 때문에 비활성). 바이너리 부재 = 행 숨김 |
| `omarchy-shell` | SAFE | package | 업스트림 verbatim(#11). 메뉴의 summon/toggle 경로 |
| `omarchy-sleep-disabled` | SAFE | package | 4.5.0. 메뉴 절전/최대 절전 행의 when 가드. 설정 파일 존재 여부만 본다 |
| `omarchy-snapshot` | DISABLED | disable | 4.6.2: 부트로더·스냅샷·초기 프로비저닝은 Omarchy 설치본 전제이며 CachyOS 부팅 구성을 바꾸지 않는다 |
| `omarchy-sudo-docker` | DISABLED | disable | 4.0.1 신규. docker 두 행(`setup/remove.security.sudoless-docker`)의 when 가드. 이 가드 자체를 올리지 않으므로 두 행이 모두 숨겨진다 — 그래서 그 삼총사를 한 묶음 DISABLED 로 분류한다 |
| `omarchy-sudo-passwordless` | SAFE | package | 0.8.0 verbatim stage. /etc/sudoers.d/99-omarchy-nopasswd-$USER + systemd-run 자동 만료. self-contained 이고 패스워드리스 sudo 를 부여하는 보안 민감 토글 |
| `omarchy-system` | SAFE | package | 4.5.0. `logout`/`reboot`/`shutdown` 을 인자로 받는다(4.0.5 의 세 헬퍼를 대신함). osd/state/close-all 전이 |
| `omarchy-system-factory-reset` | DISABLED | disable | Omarchy ISO `@factory` 전제. CachyOS PATH 에 올리지 않음. lock/logout/reboot/shutdown 과 별개 |
| `omarchy-system-lock` | SAFE | package | 메뉴 `system.lock`. `omarchy-shell lock lock` + 이미 스테이징된 `omarchy-cmd-present` |
| `omarchy-theme-bg-install` | DISABLED | disable | 테마/plymouth/브랜딩. settings 패키지 가정 |
| `omarchy-theme-bg-set` | SAFE | package | M9 배경 묶음 |
| `omarchy-theme-bg-switcher` | SAFE | package | M9 배경 묶음 |
| `omarchy-theme-extras` | SAFE | package | 4.0.1. 메뉴 `update.themes` 행의 when 가드 — 사용자 테마(`~/.config/omarchy/themes/*/.git`, symlink/worktree 제외)가 있을 때만 행을 띄운다. 디렉터리 나열뿐, 외부 omarchy 의존 0 |
| `omarchy-theme-install` | SAFE | package | 0.8.0 verbatim stage. git clone + omarchy-theme-set. SPEC §44 Tier C 에서 회수 — channel/pkg 미사용 |
| `omarchy-theme-remove` | SAFE | package | 0.8.0 verbatim stage. ~/.config/omarchy/themes rm + menu-select. SPEC §44 Tier C 회수 |
| `omarchy-theme-set` | SAFE | package | M9 테마 코어. `$OMARCHY_PATH/themes` + `default/themed` 참조 |
| `omarchy-theme-switcher` | SAFE | package | M9 테마 전환 UI |
| `omarchy-theme-update` | SAFE | package | 0.8.0 verbatim stage. 사용자 테마 git 디르 git pull. SPEC §44 Tier C 회수 |
| `omarchy-toggle-animations` | SAFE | package | 4.5.0. `omarchy-hyprland-toggle no-animations` 프런트 |
| `omarchy-toggle-bar` | SAFE | package | 0.8.0 verbatim stage. omarchy-toggle bar-off 전이(디스패처 동반 스테이징). 바 플러그인이 플래그 읽음 |
| `omarchy-toggle-crash-capture` | DISABLED | disable | 바/토글. 내장 바는 M5. 플러그인 disable이 우선 |
| `omarchy-toggle-enabled` | SAFE | package | `omarchy-theme-set-vscode` 의 skip 토글 게이트 (RUNTIME_STARTUP §18.6) |
| `omarchy-toggle-hybrid-gpu` | DISABLED | disable | 바/토글. 내장 바는 M5. 플러그인 disable이 우선 |
| `omarchy-toggle-idle` | SAFE | package | 0.8.0 verbatim stage. ~/.local/state/omarchy/indicators/stay-awake 토글. 외부 의존 0 |
| `omarchy-toggle-nightlight` | SAFE | package | 0.8.0 verbatim stage. hyprsunset 온도 토글 + shell IPC |
| `omarchy-toggle-notification-silencing` | SAFE | package | 0.8.0 verbatim stage. omarchy-shell notifications toggleDnd 2행 IPC |
| `omarchy-toggle-screensaver` | SAFE | package | 0.8.0 verbatim stage. omarchy-toggle screensaver-off 전이. 잠금 플러그인이 플래그 읽음 |
| `omarchy-toggle-touchpad` | SAFE | package | 메뉴 Hardware > Touchpad. `hyprctl eval` 즉시 토글. hypr lua 지속은 CachyOS 에서 best-effort |
| `omarchy-toggle-touchscreen` | SAFE | package | 메뉴 Hardware > Touchscreen. `hyprctl eval` 즉시 토글 |
| `omarchy-transcode` | SAFE | package | 사진·동영상 변환. imagemagick/ffmpeg(opt) |
| `omarchy-tui-install` | SAFE | package | 0.8.0 verbatim stage. ~/.local/share/applications TUI .desktop + 아이콘 |
| `omarchy-tui-remove` | SAFE | package | 0.8.0 verbatim stage. xdg-terminal-exec TUI .desktop 스캔/삭제 |
| `omarchy-update` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치. `tests/data/closure-exceptions.tsv` 등록(v0.9, milestone=never — Omarchy 패키지/채널/업데이트 시스템 자체를 취하지 않는 경계 결정, omarchy-channel-current 와 동일) |
| `omarchy-update-firmware` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-update-time` | SAFE | package | 0.8.0 verbatim stage. sudo systemctl restart systemd-timesyncd |
| `omarchy-voxtype-install` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-voxtype-remove` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-webapp-handler` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
| `omarchy-webapp-install` | SAFE | package | 0.8.0 verbatim stage. ~/.local/share/applications webapp .desktop + 아이콘. launch-webapp 가 Exec |
| `omarchy-webapp-remove` | SAFE | package | 0.8.0 verbatim stage. launch-webapp Exec .desktop 스캔/삭제 |
| `omarchy-windows-vm` | DISABLED | disable | 공식 omarchy 전체 OS 가정. 바이너리 미설치 |
<!-- MENU_AUDIT_END -->
