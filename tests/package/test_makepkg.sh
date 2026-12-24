#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

lock=$REPO_ROOT/upstream.lock
# shellcheck disable=SC1090
source "$lock"
shell_pkg=$REPO_ROOT/packages/cachy-omarchy-shell/PKGBUILD
overlay_pkg=$REPO_ROOT/packages/cachy-omarchy-overlay/PKGBUILD
field() { grep -m1 -E "^$2=" "$1" | cut -d= -f2- | tr -d "'\""; }
shell_rel=$(field "$shell_pkg" pkgrel)
overlay_ver=$(field "$overlay_pkg" pkgver)
overlay_rel=$(field "$overlay_pkg" pkgrel)
shell_artifact="$REPO_ROOT/build/cachy-omarchy-shell-${OMARCHY_VERSION}-${shell_rel}-any.pkg.tar.zst"
overlay_artifact="$REPO_ROOT/build/cachy-omarchy-overlay-${overlay_ver}-${overlay_rel}-any.pkg.tar.zst"

ss_pkg=$REPO_ROOT/packages/cachy-omarchy-screensaver/PKGBUILD
ss_artifact="$REPO_ROOT/build/cachy-omarchy-screensaver-$(field "$ss_pkg" pkgver)-$(field "$ss_pkg" pkgrel)-x86_64.pkg.tar.zst"

assert_file_exists "$ss_artifact" "screensaver makepkg artifact"
if [[ -f $ss_artifact ]]; then
  assert_contains "$(bsdtar -tf "$ss_artifact")" "usr/lib/omarchy-screensaver/omarchy-screensaver" \
    "screensaver artifact has the program the launcher execs"
  # The text is compiled in: prove the packaged one replaced upstream's.
  line=$(grep -m1 -E '[^[:space:]]' "$REPO_ROOT/overlay/defaults/screensaver.txt")
  bsdtar -xOf "$ss_artifact" usr/lib/omarchy-screensaver/omarchy-screensaver >"$COO_TEST_SANDBOX/ss"
  grep -aqF -- "$line" "$COO_TEST_SANDBOX/ss" && x=0 || x=1
  assert_eq "$x" "0" "screensaver embeds the packaged CACHYOS text"
fi
assert_file_exists "$shell_artifact" "shell makepkg artifact"
assert_file_exists "$overlay_artifact" "overlay makepkg artifact"

if [[ -f $shell_artifact ]]; then
  list=$(bsdtar -tf "$shell_artifact")
  assert_contains "$list" "usr/share/cachy-omarchy/upstream/shell/shell.qml" "shell artifact has shell.qml"
  assert_contains "$list" "usr/share/cachy-omarchy/upstream/shell/plugins/menu/manifest.json" "shell artifact has menu plugin"
  # M10: 스테이징 스크립트 단언만으로는 부족하다 — 실제 아티팩트에도 들어갔는지 단언한다.
  for h in omarchy-menu-clipboard omarchy-clipboard-open omarchy-clipboard-paste-text \
           omarchy-clipboard-paste-file omarchy-launch-browser omarchy-launch-editor \
           omarchy-launch-tui omarchy-hyprland-focus-app omarchy-menu-emoji \
           omarchy-menu-emoji-insert omarchy-osd omarchy-audio-output-volume \
           omarchy-audio-input-mute omarchy-brightness-keyboard-mute \
           omarchy-bar omarchy-shell-config omarchy-plugin-catalog \
           omarchy-system-lock omarchy-apply-lock omarchy-system omarchy-i18n omarchy-language \
           omarchy-hyprland-window-close-all omarchy-state \
           omarchy-audio-output-switch omarchy-audio-output-set-default \
           omarchy-audio-tuning omarchy-hw-match omarchy-restart-audio \
           omarchy-brightness-display omarchy-brightness-display-ddc \
           omarchy-brightness-display-apple omarchy-hw-display \
           omarchy-hyprland-monitor-focused omarchy-hyprland-monitor-focused-apple \
           omarchy-hw-touchpad omarchy-hw-touchscreen omarchy-toggle-touchpad \
           omarchy-toggle-touchscreen omarchy-toggle-input-device \
           omarchy-theme-install omarchy-theme-update omarchy-theme-remove \
           omarchy-toggle-bar omarchy-hw-laptop omarchy-hyprland-monitor-internal \
           omarchy-hyprland-toggle omarchy-capture-screenshot omarchy-capture-region \
           omarchy-powerprofiles-set omarchy-launch-webapp omarchy-sudo-passwordless \
           omarchy-menu omarchy-dns; do
    assert_contains "$list" "usr/share/cachy-omarchy/upstream/bin/$h" "shell artifact has helper: $h"
  done
  assert_contains "$list" "usr/share/cachy-omarchy/upstream/default/audio/filter-chain-host.conf" \
    "shell artifact has audio tuning host config"
  assert_contains "$list" "usr/share/cachy-omarchy/upstream/default/systemd/user/omarchy-speaker-tuning.service" \
    "shell artifact has speaker-tuning unit template"
  for f in flags.lua single-window-aspect-ratio.lua window-no-gaps.lua; do
    assert_contains "$list" "usr/share/cachy-omarchy/upstream/default/hypr/toggles/$f" \
      "shell artifact has toggle snippet: $f"
  done
  for f in bootstrap toggles paths require_all disabled-input-device workspace-layouts; do
    assert_contains "$list" "usr/share/cachy-omarchy/upstream/default/hypr/$f.lua" \
      "shell artifact has toggles seam module: $f"
  done
  for h in omarchy-system-factory-reset omarchy-system-factory-reset-finish; do
    if [[ $list == *"upstream/bin/$h"* ]]; then
      printf 'FAIL: excluded helper leaked into artifact: %s\n' "$h"
      ASSERT_FAILURES=$((ASSERT_FAILURES + 1))
    fi
  done
  if [[ $list == *"omarchy-crash-watch.service"* ]]; then
    printf 'FAIL: excluded user unit leaked into artifact: omarchy-crash-watch.service\n'
    ASSERT_FAILURES=$((ASSERT_FAILURES + 1))
  fi
  printf 'ok:   excluded helpers/units absent from artifact (if no FAIL above)\n'

  # v1.0 수용: 유지보수 런타임 패치가 **실제 빌드 산출물**에 실렸는지 여기서
  # 단언한다. 이건 스테이징 스크립트 단언이나 "테스트가 스스로 패치해 보는"
  # 검사로는 대체되지 않는다 — 그런 검사는 PKGBUILD 의 prepare() 가 패치를
  # 적용하지 않아도 전부 통과한다. 실측 근거: 패치 도입 직후 이 파일에
  # 패치 내용이 0회 들어 있었다(docs/RUNTIME_STARTUP.md).
  # 라이브 세션이 필요 없는 아티팩트 수준 검사이므로 게이트 없이 항상 돈다.
  registry_path=usr/share/cachy-omarchy/upstream/shell/services/PluginRegistry.qml
  assert_contains "$list" "$registry_path" "shell artifact has PluginRegistry.qml"
  registry_qml=$(bsdtar -xOf "$shell_artifact" "$registry_path" 2>/dev/null || true)
  if [[ -z $registry_qml ]]; then
    printf 'FAIL: 아티팩트에서 PluginRegistry.qml 을 읽지 못했다: %s\n' "$registry_path"
    ASSERT_FAILURES=$((ASSERT_FAILURES + 1))
  else
    assert_contains "$registry_qml" '"--pdeathsig"' \
      "artifact QML carries the watcher cleanup patch (prepare() applied it)"
  fi
fi
if [[ -f $overlay_artifact ]]; then
  list=$(bsdtar -tf "$overlay_artifact")
  assert_contains "$list" "usr/bin/cachy-omarchy-init" "overlay artifact has init"
  assert_contains "$list" "usr/share/cachy-omarchy/hypr/bindings.lua" "overlay artifact has autostart bindings"
fi

for artifact in "$shell_artifact" "$overlay_artifact"; do
  [[ -f $artifact ]] || continue
  list=$(bsdtar -tf "$artifact")
  if [[ $list == *etc/os-release* || $list == *etc/sddm* || $list == *boot/* || $list == *efi/* ]]; then
    printf 'FAIL: artifact contains forbidden paths: %s\n' "$artifact"
    ASSERT_FAILURES=$((ASSERT_FAILURES + 1))
  else
    printf 'ok:   artifact has no forbidden paths: %s\n' "${artifact##*/}"
  fi
done

[[ $ASSERT_FAILURES -eq 0 ]]
