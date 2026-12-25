#!/usr/bin/env bash
set -euo pipefail
src=${1:?source tree}
dest=${2:?pkgdir}
defaults=${3:?defaults dir}

install -d "$dest/usr/share/cachy-omarchy/upstream"
cp -a "$src/shell" "$dest/usr/share/cachy-omarchy/upstream/"
install -D -m644 "$src/version" "$dest/usr/share/cachy-omarchy/upstream/version"
# omarchy-show-logo 가 $OMARCHY_PATH/logo.txt 를 읽는다.
# 프레젠테이션 헬퍼와 같은 업스트림 루트에 원본 그대로 설치한다.
install -D -m644 "$src/logo.txt" "$dest/usr/share/cachy-omarchy/upstream/logo.txt"
install -D -m644 "$src/default/omarchy/omarchy-menu.jsonc" \
  "$dest/usr/share/cachy-omarchy/upstream/default/omarchy/omarchy-menu.jsonc"
# 4.5.0: 앱 런처가 숨길 .desktop 목록과, 셸이 등록하는 Hyprland 전역 단축키 목록.
# 셸(AppLibrary/GlobalShortcuts)과 default/hypr/helpers.lua 가 읽는다.
for f in launcher.hides shortcuts; do
  install -D -m644 "$src/default/omarchy/$f" \
    "$dest/usr/share/cachy-omarchy/upstream/default/omarchy/$f"
done
# 4.5.0: 셸·메뉴·헬퍼의 모든 문구가 default/i18n 카탈로그에서 온다. 없으면 화면에
# 번역 키가 그대로 나온다 — 언어를 바꾸지 않는 사용자에게도 en 이 필요하다.
cp -a "$src/default/i18n" "$dest/usr/share/cachy-omarchy/upstream/default/"
# 4.5.0: 키보드 위젯(InputMethodState.qml)이 indicator.py 를 상주시킨다. 없으면 5초마다
# 재시도하며 셸 로그에 오류를 쌓는다. omarchy-language 도 typing_setup.py 를 부른다.
cp -a "$src/default/input-methods" "$dest/usr/share/cachy-omarchy/upstream/default/"
# 4.5.0: omarchy-theme-set-glass 가 Ghostty/GTK 설정에 이 파일의 경로를 적는다.
install -D -m644 "$src/default/gtk/glass.css" \
  "$dest/usr/share/cachy-omarchy/upstream/default/gtk/glass.css"
# 바 메뉴 버튼과 메뉴 행이 font family "omarchy" 의 전용 글리프를 쓴다. 글꼴이 없으면
# 그 자리가 빈 네모가 된다. fontconfig 가 찾도록 시스템 글꼴 경로에 둔다.
install -D -m644 "$src/default/fonts/omarchy/omarchy.ttf" \
  "$dest/usr/share/fonts/omarchy/omarchy.ttf"
# 테마 런타임: colors.toml 과 default/themed/*.tpl 은 같이 진화하는 한
# 쌍이므로 셸과 같은 핀 커밋에서 함께 스테이징한다. omarchy-theme-set 은
# $OMARCHY_PATH/themes 와 $OMARCHY_PATH/default/themed 를 참조한다.
# upstream/default/ 는 바로 위 omarchy-menu.jsonc install -D 가 만든다 —
# 이 블록은 그 뒤에 있어야 한다.
cp -a "$src/themes" "$dest/usr/share/cachy-omarchy/upstream/"
# 4.6: 아이콘 세트(omarchy-icons-*), 기본 편집기 MIME 처리기
# (omarchy-cmd-editor-mimetypes).
cp -a "$src/icons" "$dest/usr/share/cachy-omarchy/upstream/"
install -D -m644 "$src/applications/omarchy-launch-editor.desktop" \
  "$dest/usr/share/cachy-omarchy/upstream/applications/omarchy-launch-editor.desktop"
# 4.6: 기본 dock 이 고정하는 Browser·Terminal 항목. 없으면 dock 이 두 자리를 조용히
# 비운다. 나머지 고정 앱은 리포에 없거나 올리지 않는 omarchy-agent 다. MimeType 은
# 뺀다: 링크를 이 항목으로 돌리는 hyprland-mimeapps.list 를 싣지 않으므로, 남기면
# 기본 브라우저를 정하지 않은 시스템에서 http 처리기 후보로만 끼어든다.
install -d "$dest/usr/share/applications"
for f in omarchy-browser omarchy-terminal; do
  sed '/^MimeType=/d' "$src/applications/$f.desktop" >"$dest/usr/share/applications/$f.desktop"
  chmod 644 "$dest/usr/share/applications/$f.desktop"
  install -D -m644 "$src/applications/icons/$f.png" \
    "$dest/usr/share/icons/hicolor/512x512/apps/$f.png"
done
cp -a "$src/default/themed" "$dest/usr/share/cachy-omarchy/upstream/default/"
# 스피커 튜닝 템플릿. omarchy-audio-tuning on 이 $OMARCHY_PATH/default/audio 와
# default/systemd/user/omarchy-speaker-tuning.service 를 읽는다. 패키지는
# 사용자 ~/.config/pipewire 나 systemd --user 유닛을 만들지 않는다 — 헬퍼가
# 사용자가 on 을 실행할 때만 복사한다. 패키지가 켜는 유닛은 아래 블록에 따로 있다.
cp -a "$src/default/audio" "$dest/usr/share/cachy-omarchy/upstream/default/"
install -D -m644 "$src/default/systemd/user/omarchy-speaker-tuning.service" \
  "$dest/usr/share/cachy-omarchy/upstream/default/systemd/user/omarchy-speaker-tuning.service"
# 기본으로 켜는 사용자 유닛 (SPEC §17 "User units" 의 닫힌 목록). 화면에 연결하지 않는
# 세션 감시라 셸과 달리 유닛으로 돌린다. 업스트림은 첫 실행 때 systemctl enable 하지만
# 우리는 사용자 홈에 쓰지 않으므로, 유닛의 WantedBy= 와 같은 링크를 패키지가 싣는다.
# 끄려면 사용자가 systemctl --user mask 한다.
for unit in omarchy-sleep-lock omarchy-recover-internal-monitor; do
  install -D -m644 "$src/default/systemd/user/$unit.service" \
    "$dest/usr/lib/systemd/user/$unit.service"
  target=$(sed -n 's/^WantedBy=//p' "$src/default/systemd/user/$unit.service")
  [[ $target =~ ^[a-z-]+\.target$ ]] \
    || { printf 'error: unexpected WantedBy in %s: %s\n' "$unit" "$target" >&2; exit 1; }
  install -d "$dest/usr/lib/systemd/user/$target.wants"
  ln -sf "../$unit.service" "$dest/usr/lib/systemd/user/$target.wants/$unit.service"
done
# 4.5.0: 지문이 등록된 사용자에게 omarchy-apply-lock 이 설치하는 fprintd 복구 파일.
# 없으면 그 헬퍼가 PAM 지문 설정에 이르기 전에 실패한다. 패키지는 시스템 경로에
# 직접 설치하지 않는다 — 헬퍼가 필요할 때만 복사한다.
for f in system-sleep/fprintd-resume system/fprintd.service.d/10-stop-timeout.conf; do
  install -D -m644 "$src/default/systemd/$f" \
    "$dest/usr/share/cachy-omarchy/upstream/default/systemd/$f"
done
# 하이프랜드 토글 스니펫: omarchy-hyprland-toggle 의 on() 경로가
# $OMARCHY_PATH/default/hypr/toggles/$FLAG.lua 를 사용자 hypr 설정으로 복사한다
# (bin/omarchy-hyprland-toggle 의 FLAG_SOURCE). 정적 lua 조각 모음이다 — 4.5.0 이
# 모서리/투명도/유리 효과/애니메이션 조각을 더했다. default/hypr 전체가 아니라 이 디렉터리와 바로 아래 seam 모듈만 올린다 (나머지 hypr 설정은
# CachyOS 소유).
install -d "$dest/usr/share/cachy-omarchy/upstream/default/hypr"
cp -a "$src/default/hypr/toggles" \
  "$dest/usr/share/cachy-omarchy/upstream/default/hypr/toggles"
# toggles seam (#12): overlay/hypr/bindings.lua 가 bootstrap.lua 로 package.path 를
# 세운 뒤 require("default.hypr.toggles") 를 부른다. 그 require 체인이 닿는
# 모듈만 verbatim 으로 올린다 — default/hypr 의 나머지(envs/input/bindings 등)는
# 여전히 CachyOS 소유다. 4.5.0: workspace-layouts 가 workspace-modes 를, 그것이
# helpers 를 부르고, window-glassy/bar-glassy 토글이 glass 를 부른다.
for f in bootstrap toggles paths require_all disabled-input-device workspace-layouts \
  workspace-modes helpers glass monitor-settings; do
  install -D -m644 "$src/default/hypr/$f.lua" \
    "$dest/usr/share/cachy-omarchy/upstream/default/hypr/$f.lua"
done
# 바·패널 위젯이 bare name 으로 부르는 업스트림 helper 를 verbatim 으로
# 스테이징한다 (셸 래퍼가 $OMARCHY_PATH/bin 을 셸 프로세스 PATH 에 붙인다).
# 목록은 위젯 실측에서 나왔다.
# 앞의 두 개는 키바인딩 UI (omarchy-menu-keybindings) 도 쓴다.
# reminder/agent-usage 묶음(Tier B)은 기능 단위로 함께 있어야 성립한다:
# omarchy-reminder 는 omarchy-notification-send 를 부르고, agents 패널은
# omarchy-agent-usage-update 가 CLI 별 수집기를 부른다. 수집기는 해당 CLI 가
# 없으면 조용히 빈다.
# omarchy-menu-keybindings 는 패치(0003)가 적용된 트리에서 스테이징된다:
# 데이터 수집만 CachyOS 설정에 맞춘 적응이다 (PATCHES.md). 나머지 업스트림
# bin/ 은 전체 OS 가정이라 여전히 넣지 않는다 (docs/COMMAND_AUDIT.md).
# 테마 체인: omarchy-theme-set 의 critical path + 배경 묶음 + 메뉴 UI
# 프론트(omarchy-menu-images). yq 는 핀 커밋에서 불필요 (감사 실측).
# browser/keyboard/install/update/remove 는 제외.
# 4.0.3 은 post 훅 두 개를 더했다. omarchy-theme-set-t3code 는 자체완결
# (홈에만 쓰고 T3 Code 상태 디렉터리가 없으면 exit 0)이라 Tier B 로 올린다.
# omarchy-theme-set-hermes 는 미스테이징 omarchy-install-hermes-cli 를 준비
# 프로브로 부르고 hermes-desktop 을 전제하므로 제외한다
# (tests/data/closure-exceptions.tsv 에 사유 기록).
# omarchy-toggle-enabled 는 theme-set-vscode 의 skip 토글 게이트 — 사용자
# 상태의 존재만 읽는 1행 테스트라 shim 없이 원본을 둔다.
# 유틸리티 플러그인 체인: clipboard/emojis/OSD
# 오버레이는 이미 기본 로드되고 QML 이 $OMARCHY_PATH/bin 의 helper 를 부른다.
# clipboard-open 의 launch-browser/editor/tui/hyprland-focus-app 은 전이
# closure 다. brightness-keyboard-mute 는 이름과 달리 mic-mute LED no-op
# 가드 helper — audio-input-mute 가 무조건 부르므로 빼면 command not found 가
# 샌다 (D7). 이후 확장에서 audio-output-switch/audio-tuning 과
# brightness-display 체인, touchpad/touchscreen 가드를 verbatim 으로 올렸다.
# omarchy-hw-laptop 과 monitor-internal 체인은 실제로 아래에 스테이징된다
# (hw-laptop 은 hw-laptop 가드 절 참고) — M10 D6 이 배제를 결정했으나 이후
# 개정에서 뒤집혔다(v0.9 rebaseline, UPSTREAM.md/SPEC.md 정정과 함께).
# XF86 키는 여전히 주입하지 않는다.
# 노출 집합 = 스테이징 집합 (SPEC §45). 이 배열이 단일 정의다 — 아래 두 루프가
# 같은 배열을 돌기 때문에 스테이징 목록과 /usr/bin 노출 목록이 갈라질 수 없다.
# tests/package/test_usr_bin_helpers.sh 가 `helpers=(` 로 이 블록을 파싱한다.
# 메뉴 style.bar + 세션 lock/logout/reboot/shutdown (4.5.0 부터 뒤의 셋은
# omarchy-system <logout|reboot|shutdown> 하나다). factory-reset 은
# Omarchy ISO @factory 전제라 PATH 에 올리지 않는다. 전이는 메뉴 exec 가
# 극장 실패하지 않도록 기능 단위로 묶는다: omarchy-bar 는 source
# omarchy-shell-config 후 omarchy-plugin-catalog / omarchy-shell IPC 를
# 부르고, omarchy-system 은 omarchy-osd(이미 위) +
# omarchy-hyprland-window-close-all + omarchy-state 를 부른다.
# omarchy-apply-lock 은 omarchy-system-lock 의 전제라 같이 온다. 업스트림은
# 이것을 install/config/lockscreen-pam.sh 에서 한 번 돌려
# /etc/pam.d/omarchy-lock-password 를 만드는데, 우리는 업스트림 설치
# 스크립트를 쓰지 않으므로 그 파일이 생길 자리가 없었다. 없으면 lock 플러그인
# (shell/plugins/lock/Service.qml:485 FileView)이 passwordPamConfigured=false
# 로 남고 IPC lock.lock 이 "missing-pam" 을 돌려주는데, omarchy-system-lock 은
# 그 출력을 >/dev/null 로 버려서 exit 0 으로 아무 일도 안 한다. 전이는
# omarchy-cmd-present + omarchy-shell 뿐이라 둘 다 이미 있다.
# 스탠자 자체는 우리가 복사하지 않는다 — 업스트림 소유다.
helpers=(
  omarchy-menu-select
  # 공유(LocalSend)·미디어 변환·셸 플러그인 관리. 패키지 설치 없이 동작한다.
  # file-select 는 xdg-desktop-portal 파일 선택기를 쓰는 Python(python-gobject).
  # plugin-add 는 사용자가 고른 git 저장소의 QML 을 ~/.config/omarchy/plugins 에
  # 받는다 — 업스트림처럼 확인을 거친다.
  omarchy-file-select
  omarchy-menu-share
  omarchy-transcode
  omarchy-menu-file
  omarchy-menu-plugin
  omarchy-plugin-add
  omarchy-plugin-remove
  omarchy-plugin-update
  omarchy-plugin-enable
  omarchy-plugin-disable
  omarchy-plugin-clone
  omarchy-plugin-list
  omarchy-plugin-validate
  omarchy-cmd-present
  omarchy-audio-output-sink
  omarchy-network-status
  omarchy-network-band
  omarchy-monitor-state
  omarchy-hyprland-monitor-scaling
  omarchy-reminder
  omarchy-notification-send
  omarchy-agent-usage-update
  omarchy-agent-usage-claude
  omarchy-agent-usage-codex
  omarchy-agent-usage-fireworks
  omarchy-theme-set
  omarchy-theme-set-templates
  omarchy-theme-color
  omarchy-theme-list
  omarchy-theme-current
  omarchy-theme-osc
  omarchy-theme-colors-from-alacritty
  omarchy-hook
  omarchy-restart-terminal
  omarchy-restart-hyprctl
  omarchy-restart-btop
  omarchy-restart-opencode
  omarchy-restart-helix
  omarchy-menu-images
  omarchy-theme-switcher
  omarchy-theme-bg-set
  omarchy-theme-bg-next
  omarchy-theme-bg-current
  omarchy-theme-bg-switcher
  omarchy-theme-bg-cache
  omarchy-theme-set-foot
  omarchy-theme-set-tmux
  omarchy-theme-set-gnome
  omarchy-theme-set-pi
  omarchy-theme-set-claude
  omarchy-theme-set-t3code
  omarchy-theme-set-vscode
  omarchy-theme-set-obsidian
  omarchy-toggle-enabled
  omarchy-menu-clipboard
  omarchy-clipboard-open
  omarchy-clipboard-paste-text
  omarchy-clipboard-paste-file
  omarchy-launch-browser
  omarchy-launch-editor
  omarchy-launch-tui
  omarchy-hyprland-focus-app
  omarchy-menu-emoji
  omarchy-menu-emoji-insert
  omarchy-osd
  omarchy-audio-output-volume
  omarchy-audio-input-mute
  omarchy-brightness-keyboard-mute
  omarchy-bar
  omarchy-shell-config
  omarchy-shell
  omarchy-launch-shell
  omarchy-plugin-catalog
  omarchy-system-lock
  omarchy-apply-lock
  omarchy-system
  omarchy-hyprland-window-close-all
  omarchy-state
  omarchy-audio-output-switch
  omarchy-audio-output-set-default
  omarchy-audio-tuning
  omarchy-hw-match
  omarchy-restart-audio
  # audio input/sink pair: Audio 패널 입력 기본값 + 싱크 선택 목록.
  # input-set-default 는 output-set-default 의 입력측 대칭 (wpctl/pactl).
  # sink-availability 는 audio-tuning(staged) fronted-sink 만 부른다.
  omarchy-audio-input-set-default
  omarchy-audio-sink-availability
  omarchy-brightness-display
  omarchy-brightness-display-ddc
  omarchy-brightness-display-apple
  omarchy-hw-display
  omarchy-hyprland-monitor-focused
  omarchy-hyprland-monitor-focused-apple
  omarchy-hw-touchpad
  omarchy-hw-touchscreen
  omarchy-toggle-touchpad
  omarchy-toggle-touchscreen
  omarchy-toggle-input-device
  # ── verbatim 확장: 감사 실측이 "공식 omarchy 전체 OS 가정" 분류를
  # 뒤집은 명령들. 전부 업스트림 원본 그대로 올린다 — 래퍼/적응 카피 없음.
  # docs/COMMAND_AUDIT.md 의 감사 실측과 테스트 전수가 근거다.
  #
  # 캡처 묶음: screenshot/screenrecording/-with-webcam/qr/text 는
  # omarchy-capture-region/-webcam-list/-webcam-resize 전이 closure 다.
  # 중하드웨어 도구(gpu-screen-recorder/tesseract/zbarimg/mpv)는 optdepend —
  # 부재 시 조용히 빈 결과/exit 1, 셸을 죽이지 않는다.
  omarchy-capture-qr
  omarchy-capture-text
  omarchy-capture-screenshot
  omarchy-capture-screenrecording
  omarchy-capture-screenrecording-with-webcam
  omarchy-capture-region
  omarchy-capture-webcam-list
  omarchy-capture-webcam-resize
  # 하이프랜드 토글 묶음: window/monitor/workspace 토글 본체 + 그 전이
  # 디스패처(toggle/-toggle-enabled/-toggle-disabled/-monitor-laptop/
  # -monitor-external-active). on() 경로가 $OMARCHY_PATH/default/hypr/toggles
  # 의 정적 lua 스니펫을 복사한다 — 아래 데이터 cp 로 같이 올린다.
  omarchy-hyprland-window-gaps-toggle
  omarchy-hyprland-window-single-square-aspect-toggle
  omarchy-hyprland-workspace-layout-toggle
  omarchy-hyprland-monitor-internal
  omarchy-hyprland-monitor-internal-mirror
  omarchy-hyprland-toggle
  omarchy-hyprland-toggle-enabled
  omarchy-hyprland-toggle-disabled
  omarchy-hyprland-monitor-laptop
  omarchy-hyprland-monitor-external-active
  # 뚜껑 닫기(switch:off:Lid Switch, default/hypr/bindings/utilities.lua:35).
  # disable_internal() 이 ~/.local/state/omarchy/toggles/hypr/*.lua 를 쓰고
  # hyprctl reload 하므로, overlay/hypr/bindings.lua 의 toggles sweep 블록이
  # 먼저 있어야 한다(v0.11 seam). 우리가 hyprctl reload 를 추가하지는
  # 않는다 — 뚜껑 스위치라는 명시적 하드웨어 동작에 대한 업스트림 설계다.
  omarchy-hyprland-monitor-clamshell
  # 가시성/잠금화면 토글: 본체가 `omarchy-toggle <flag>-off` 디스패처를 부른다.
  # omarchy-toggle 은 ~/.local/state/omarchy/toggles/<flag> 파일을 뒤집는 순수
  # 사용자 상태 플리퍼(omarchy-toggle-enabled 와 동일 티어). crash-capture 는
  # 미출시 user unit 이 필요해 제외. nightlight/idle/notification-silencing 는
  # IPC 또는 사용자 상태 파일만 건드린다.
  omarchy-toggle-bar
  omarchy-toggle-screensaver
  omarchy-toggle
  omarchy-toggle-idle
  omarchy-toggle-nightlight
  omarchy-toggle-notification-silencing
  # 파워프로파일: powerprofilesctl + busctl(UPower). -set 이 -list 를 부른다.
  omarchy-powerprofiles-list
  omarchy-powerprofiles-set
  # 기본 앱 설정: xdg-settings/xdg-terminal-exec + 사용자 상태. omarchy-* 의존 0.
  omarchy-default-browser
  omarchy-default-editor
  omarchy-default-terminal
  # 웹앱/TUI 런치 묶음: launch-webapp 가 keystone — .desktop Exec 추출 후
  # uwsm-app --app=$url. discord-community 와 webapp-install(.desktop 가
  # launch-webapp 를 가리킴) 이 전이. webapp-remove/tui-remove 는 메뉴 선택으로
  # 삭제. tui-install/webapp-install 은 gum(이미 다른 staged helper 의 런타임
  # 불변) + curl + gtk-update-icon-cache.
  omarchy-launch-webapp
  omarchy-launch-discord-community
  omarchy-webapp-install
  omarchy-webapp-remove
  omarchy-tui-install
  omarchy-tui-remove
  # 하드웨어 탐지 가드: sysfs/DMI/hyprctl 만 읽는 when/checked 프로브.
  # hw-laptop 은 laptop-display/mirror 행을 드러내는데 그 action 이 위
  # monitor-internal 스크립트로 라우팅된다(스테이징됨). hw-webcam 은
  # capture-webcam-list 전이. haptic-touchpad 행은 cmd-present 가드로 opt-in.
  omarchy-hw-laptop
  omarchy-hw-webcam
  omarchy-hw-dell-xps-haptic-touchpad
  # 단독 self-contained: 표준 도구 + 이미 staged helper 만.
  omarchy-battery-low
  omarchy-menu
  omarchy-menu-timezone
  omarchy-menu-keybindings
  omarchy-menu-tmux-keybindings
  omarchy-dns
  omarchy-font-current
  omarchy-font-list
  omarchy-hibernation-available
  omarchy-refresh-config
  omarchy-restart-bluetooth
  omarchy-restart-wifi
  omarchy-restart-trackpad
  omarchy-update-time
  # battery-status: Power 패널 Panel.qml:210 직접 호출, 외부 omarchy 의존 0.
  omarchy-battery-status
  # system-stats: 바 monitor 위젯 구동 기계. /proc 읽기 + top 뿐, 외부
  # omarchy 의존 0 (감사 실측, closure-exceptions 0.10.0 행 회수).
  omarchy-system-stats
  # theme-refresh: 현재 테마 재적용 9줄 래퍼. omarchy-theme-set(staged)만
  # 호출하는 체인 깊이 1 (감사 실측, closure-exceptions 0.10.0 행 회수).
  omarchy-theme-refresh
  # bluetooth power/device pair: 바 Bluetooth 위젯 기본 배치,
  # rfkill/bluetoothctl만. power 는 외부 omarchy 의존 0, device 는 power 만 부른다.
  omarchy-bluetooth-power
  omarchy-bluetooth-device
  # weather location/status pair: bar weather 위젯 기본 배치,
  # curl+BASE. location 은 외부 omarchy 의존 0, status 는 location 만 부른다.
  omarchy-weather-location
  omarchy-weather-status
  omarchy-sudo-passwordless
  # 테마 사용자 설치/갱신/삭제: git clone/pull + rm -rf ~/.config/omarchy/themes.
  # SPEC §44 Tier C "network installs" 제외에서 회수 — 스크립트는 self-contained
  # 이고 omarchy-theme-set(staged) 만 부른다. channel/pkg 인프라 미사용.
  omarchy-theme-install
  omarchy-theme-remove
  omarchy-theme-update
  # 4.0.1: git-url-check 는 theme-install / plugin-add 가 clone 전 URL 을
  # 검증할 때 부르는 순수 bash 가드(ext::/fd:: 전송 차단). theme-extras 는
  # 메뉴 "Extra Themes" 행의 when 가드(사용자 테마 디렉터리 나열, 외부
  # omarchy 의존 0). 둘 다 새 외부 패키지 의존을 만들지 않는다.
  omarchy-git-url-check
  omarchy-theme-extras
  # Session lifecycle: 가드와 프로브.
  # omarchy-cmd-missing: 헬퍼들이 `if omarchy-cmd-missing X` 가드로 쓴다. 없으면 127 로
  #   끝나 bash if 가 거짓으로 읽고 가드를 통과해 버린다(fail-safe 붕괴).
  # hw-laptop-closed / hw-external-monitors / hw-clamshell: 뚜껑+외부모니터
  #   판정 체인. 전부 /proc·/sys 읽기뿐인 순수 프로브로 외부 의존이 없다.
  omarchy-cmd-missing
  # 4.0.5: 브라우저/웹앱 런처가 부르는 쌍. omarchy-cmd-default-browser 는
  #   mimeapps.list 를 직접 읽어 기본 브라우저 desktop ID 를 낸다(없으면 launch-browser
  #   가 브라우저를 못 고른다). omarchy-cmd-browser-handoff 는 실행 중 크로미움
  #   계열에 소켓으로 URL 을 넘기고, 실패하면 호출자가 새로 띄운다. 둘 다 새
  #   omarchy-* 의존이 없고 socat 은 부재 시 실패 → fallback 으로 흡수된다.
  omarchy-cmd-default-browser
  omarchy-cmd-browser-handoff
  omarchy-hw-laptop-closed
  omarchy-hw-external-monitors
  omarchy-hw-clamshell
  # 키보드 백라이트. lock 플러그인 runBlank() 와 XF86Kbd* 바인딩이 부른다.
  # brightnessctl(OPT) 은 이미 optdepends, omarchy-osd 는 이미 스테이징.
  omarchy-brightness-keyboard
  # wake 끝단: idle/Service.qml:106 과 lock/Service.qml:406(runWake) 이 부른다.
  # 자체 체인은 brightness-display(기존) + brightness-keyboard + clamshell 셋뿐.
  omarchy-system-wake
  # 스크린세이버. idle/Service.qml 과 메뉴 system.screensaver 가 부른다. 4.6 부터
  # 런처는 /usr/lib/omarchy-screensaver/ 의 네이티브 프로그램을 exec 하기만 한다
  # (cachy-omarchy-screensaver 패키지).
  omarchy-launch-screensaver
  # 바 투명 모드 텍스트 대비색. Bar.qml:834 가
  # requestedTransparent 일 때만 부른다 — 부재 시 Process 가 조용히 실패해
  # 투명 바 텍스트가 테마 전경색으로 고정된다(크래시 아님, 가시적 결손).
  # 이미 스테이징된 omarchy-cmd-present 하나만 부르는 자체완결 스크립트라
  # verbatim 으로 올린다. 새 외부 의존은 magick(ImageMagick) 하나뿐이고
  # OPT 다 — 부재 시 omarchy-cmd-present magick 가드가 fallback() 으로
  # 빠져 텍스트색이 그냥 테마 전경색이 된다(fail-safe, PKGBUILD optdepends).
  omarchy-bar-text-color
  # gum 프레젠테이션 레이어. 메뉴의
  # update.hardware.audio(omarchy-restart-audio),
  # setup.security.passwordless-sudo(omarchy-sudo-passwordless),
  # setup.network.dns.custom(omarchy-dns) 행이 이 런처를 거친다.
  # restart-gum 은 source 되고, show-logo/show-done 은 터미널 안에서 실행되므로
  # 네 헬퍼와 위의 logo.txt 를 기능 단위로 verbatim 스테이징한다.
  # gum 과 xdg-terminal-exec 은 이미 depends,
  # uwsm-app 은 uwsm 패키지 소유라 새 의존 선언은 없다.
  omarchy-restart-gum
  omarchy-show-logo
  omarchy-show-done
  omarchy-launch-floating-terminal-with-presentation
  # 4.5.0 다국어: 거의 모든 헬퍼가 omarchy-i18n 으로 문구를 얻는다. omarchy-language
  # 는 언어를 읽고 바꾼다(메뉴 Setup > Language). 시스템에 이미 있는 로케일로는
  # 바뀌지만, 새 로케일을 만드는 omarchy-locale-generate 는 레지스트리 경로가
  # /usr/share/omarchy 로 고정돼 있어 올리지 않는다(closure-exceptions.tsv).
  omarchy-i18n
  omarchy-language
  # 4.6: omarchy-language 가 source 하는 로케일 함수 모음 (패치 0006).
  omarchy-locale-session
  # 4.5.0 작업 공간 레이아웃과 dock. dock 은 floating 작업 공간에서만 보인다.
  omarchy-dock
  omarchy-hyprland-workspace-layout-current
  omarchy-hyprland-workspace-layout-default
  # 4.5.0 메뉴 Appearance: 창 모서리/투명도/애니메이션. 모두 사용자 상태 디렉터리의
  # toggle 조각만 바꾸며, 투명도는 theme-set-glass 로 현재 테마의 터미널 설정을 고친다.
  omarchy-hyprland-corners
  omarchy-hyprland-window-transparency
  omarchy-toggle-animations
  omarchy-theme-set-glass
  # 4.5.0 omarchy-theme-set 이 부르는 훅. fcitx5 는 테마 디렉터리가 이미 있을 때만,
  # hunk 는 실행 중일 때만 동작한다. 배경 인트로 영상은 owe 가 있어야 재생된다.
  omarchy-theme-set-fcitx5
  omarchy-theme-set-hunk
  omarchy-theme-bg-boot-intro
  # 4.5.0 메뉴 when 가드와 네트워크 패널.
  omarchy-sleep-disabled
  omarchy-network-wifi-connected
  omarchy-network-captive-portal
  # 4.5.0 이 기존 헬퍼에서 떼어낸 부품: 녹화 프로세스 판별, 웹앱 창 클래스,
  # omarchy-sudo-passwordless 가 source 하는 보안 함수 모음.
  omarchy-capture-screenrecording-process
  omarchy-webapp-window-class
  omarchy-security-functions
  # 위 두 사용자 유닛의 ExecStart 와 그 전이.
  omarchy-system-sleep-monitor
  omarchy-system-sleep-lock
  omarchy-hw-recover-internal-monitor
  # 잠근 채 죽은 셸의 잠금을 새 셸이 이어받을지 판별한다(lock/Service.qml, 패치 0009, #20).
  omarchy-hyprland-session-locked
  omarchy-hyprland-session-lock-stranded
  # ── 4.6 ──
  # 패널이 부르는 것: 모니터(배치·해상도·회전·저장), 배터리 충전 한도, 블루투스,
  # Wi-Fi, Shure MV7+, 트레이 항목 메뉴, 나이트라이트.
  omarchy-hyprland-monitor-identity
  omarchy-hyprland-monitor-layout
  omarchy-hyprland-monitor-persist
  omarchy-hyprland-monitor-resolution
  omarchy-hyprland-monitor-rotate
  omarchy-battery-limit
  omarchy-bluetooth
  omarchy-network-wifi
  omarchy-audio-mv7plus
  omarchy-tray-context-menu
  omarchy-runs-hyprsunset
  # toggle-touchpad/-touchscreen 과 toggle-animations 가 옮겨 간 곳.
  omarchy-device-touchpad
  omarchy-device-touchscreen
  omarchy-hyprland-animations-off
  # launch-tui 와 default-editor 가 새로 부른다.
  omarchy-launch-terminal
  omarchy-cmd-terminal-cwd
  omarchy-cmd-editor-mimetypes
  # 메뉴: dock 초기화, 설명서, 중국/글로벌 판별 가드(읽기 전용).
  omarchy-refresh-dock
  omarchy-launch-manual
  # 앱 목록이 고른 앱의 버전을 보여 준다(shell/services/AppLibrary.qml). pacman -Qo 읽기 전용.
  omarchy-launch-versions
  omarchy-region
  omarchy-region-cn
  omarchy-region-global
  # 테마 훅과 아이콘 세트. 아이콘 데이터는 위에서 icons/ 를 함께 올린다.
  omarchy-theme-available
  omarchy-hw-match-device-tree
  omarchy-theme-bg-generate
  omarchy-theme-icon-palette
  omarchy-theme-set-herdr-app
  omarchy-theme-set-icons
  omarchy-theme-set-qt
  omarchy-icons-current
  omarchy-icons-list
  omarchy-icons-preview
  omarchy-icons-set
  omarchy-icons-switcher
  omarchy-icons-install
  omarchy-icons-remove
  omarchy-icons-update
  omarchy-icons-extras
  # 에이전트 패널이 로고 경로를 묻는다.
  omarchy-agent-logo
)

for helper in "${helpers[@]}"; do
  install -D -m755 "$src/bin/$helper" \
    "$dest/usr/share/cachy-omarchy/upstream/bin/$helper"
done

# 업스트림 프로덕션과 같은 노출 방식이다 (upstream default/bash/env-bootstrap
# 주석: 프로덕션에서는 helper 가 이미 /usr/bin/omarchy-* 로 있다). 실체는
# 옮기지 않는다 — /usr/bin 은 상대 심링크로 만든 평평한 뷰다.
install -d "$dest/usr/bin"
for helper in "${helpers[@]}"; do
  ln -sf "../share/cachy-omarchy/upstream/bin/$helper" "$dest/usr/bin/$helper"
done
# 정본 shell.json 은 overlay/defaults 에 있고 핀 커밋 업스트림 원본과 동일하다
# (M8 원칙 0: 억제는 실측 충돌이 있을 때만). 그래도 업스트림 파일을 그냥 두지
# 않고 우리 정본에서 설치한다 — 그래야 리베이스로 기본값이 조용히 바뀌면
# tests/runtime/test_shell_config.sh 의 핀 커밋 대조가 그것을 잡는다.
install -D -m644 "$defaults/shell.json" \
  "$dest/usr/share/cachy-omarchy/upstream/config/omarchy/shell.json"
install -D -m644 "$src/LICENSE" "$dest/usr/share/licenses/cachy-omarchy-shell/LICENSE"

# 싣지 않은 헬퍼를 부르는 메뉴 행을 뺀다. 헬퍼를 모두 실은 뒤여야 한다.
python3 "$(dirname "${BASH_SOURCE[0]}")/filter-menu.py" \
  "$dest/usr/share/cachy-omarchy/upstream/default/omarchy/omarchy-menu.jsonc" \
  "$src/bin" "$dest/usr/share/cachy-omarchy/upstream/bin"
