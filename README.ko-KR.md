# Cachy Omarchy Overlay

*[English README](README.md)*

CachyOS + Hyprland에서 [Omarchy](https://github.com/basecamp/omarchy) Quattro 셸을
**업스트림 그대로** 구동하기 위한 Arch 패키지 오버레이.

런처를 재구현하지 않는다. 공식 Omarchy 저장소를 커밋 단위로 핀하고, 필요한 런타임만
추출·패키징하며, 패치가 꼭 필요할 때만 최소한으로 적용한다(SPEC §1).

```text
SUPER + SPACE  →  Omarchy Quattro 런처 / 메뉴
SUPER + K      →  Omarchy 스타일 키바인딩 뷰어
```

## 구성 요소

세 개의 Arch 패키지를 만든다.

| 패키지 | 버전 | 역할 |
|---|---|---|
| `cachy-omarchy-shell` | 4.6.2-4 | 핀된 Omarchy Quattro 셸 런타임 (Quickshell 트리, `omarchy-settings` 제외) |
| `cachy-omarchy-overlay` | 1.0.2-12 | CachyOS 통합 계층 (래퍼 명령, Hyprland 바인딩, 기본값) |
| `cachy-omarchy-screensaver` | 1.3.1-2 | 업스트림의 네이티브 `omarchy-screensaver`. CACHYOS 문구를 넣어 소스에서 빌드한다 |

업스트림 핀은 `upstream.lock`이 관리한다 (현재 `basecamp/omarchy @ v4.6.2`,
`ce72105`).

오버레이의 설정·진단 명령 3개 (`/usr/bin`):

- `cachy-omarchy-bindings` — 사용자 Hyprland 설정에 관리 source 블록 주입/제거
- `cachy-omarchy-init` — 최초 1회 사용자 설정 생성 (기존 파일 덮어쓰지 않음)
- `cachy-omarchy-doctor` — 읽기 전용 진단 (테마 상태 포함)

런타임 명령은 감사된 업스트림 helper 집합을 쓴다. `omarchy-menu toggle`은 런처,
`omarchy-menu-keybindings`는 키바인딩 뷰어, `omarchy-theme-set`은 테마 적용,
`omarchy-shell`은 IPC 요청을 담당한다. `omarchy-restart-shell`은 오버레이가
구현한 잠금 인지 재시작 명령이다. 이전 `cachy-omarchy-shell`·
`cachy-omarchy-launcher` 실행 명령은 삭제됐고, `cachy-omarchy-shell`은 런타임
패키지 이름으로만 남아 있다.

메뉴에서는 LocalSend 로 클립보드·파일·폴더를 공유하고(`Trigger > Share`, `localsend` 가
설치돼 있을 때만 보인다), 사진·동영상을 변환하며(`Trigger > Transcode`), 셸 플러그인을
관리한다(`Setup > Plugins`). git URL 로 추가한 플러그인은 셸 안에서 실행되는 외부 코드다.
이 패키지가 싣지 않는 헬퍼를 부르는 업스트림 메뉴 행(대부분 패키지 설치·삭제)은 메뉴에서 뺀다.

## 세션 요구사항

로그인할 때 **Hyprland (uwsm-managed)** 를 선택해야 한다. 셸·오버레이 패키지는 공식
`omarchy` 패키지와 같은 `/usr/bin/omarchy-*` 이름을 소유하므로 서로 충돌한다.

## 테마

업스트림 테마 파이프라인을 그대로 쓴다. 첫 `cachy-omarchy-init` 이 테마가
없을 때만 "Tokyo Night" 를 시드한다.

```bash
omarchy-theme-set "Nord"     # 전환 — 셸 재시작 없이 바·메뉴에 반영
```

또는 런처 메뉴의 `Style > Theme`. 테마 상태는 업스트림과 같은
`~/.local/state/omarchy/current/theme/` 에 있고, 사용자 오버레이
(`~/.config/omarchy/themes/<name>/`)가 패키지 테마 위에 합쳐진다.

## 유틸리티 플러그인

업스트림 first-party 플러그인 다섯 개 — clipboard·emojis·image-picker·
reminders·OSD — 는 업스트림 규칙상 기본 로드된다. 그 QML 이 부르는
helper 와 런타임 의존성(`jq`, `wl-clipboard`, `wtype`, `wireplumber`,
`pipewire-pulse`, `xdg-utils`)을 패키지가 함께 닫는다.

- **Clipboard** — 메뉴의 clipboard 항목 또는 `omarchy.clipboard` 토글. 히스토리는
  업스트림과 같은 `~/.local/state/omarchy/clipboard-history.json` (최대 300개,
  로컬 전용)에 기록되며, 민감한 selection(비밀번호 관리자 hint 등)은 저장하지
  않는다. `cachy-omarchy-doctor` 가 경로와 항목 수를 읽기 전용으로 보고한다.
  지우는 것은 사용자의 명시 동작뿐이다.
- **Emojis** — 메뉴의 Emoji 항목. 선택한 emoji 를 clipboard 에 넣고 focused 앱에
  한 번 붙여넣는다. 취소는 아무 side effect 도 없다.
- **Image picker** — 테마/배경 선택 등에 쓰이는 업스트림 image-grid
  (`omarchy-menu-images` 경로 그대로).
- **Reminders** — `omarchy-reminder -i`/메뉴에서 설정. user systemd 타이머
  (`omarchy-reminder-*.timer`)와 `${XDG_RUNTIME_DIR:-/tmp}/omarchy-reminders/`
  메타데이터만 사용한다 — system 유닛·`/etc`·root 없음.
- **OSD** — 볼륨/마이크 뮤트 helper 와 `omarchy-osd` 가 upstream `omarchy.osd`
  패널을 띄운다. 감사된 helper 는 `/usr/bin/omarchy-*`로 노출되며, 올바르게
  동작하려면 그래픽 uwsm 세션이 공급하는 `OMARCHY_PATH`가 필요하다. XF86 미디어 키 바인딩은 주입하지 않는다 — 도달 경로는
  명시적 CLI/메뉴뿐이다 (화면 밝기 체인은 범위 밖).

## Weather 위젯

바 weather 위젯과 패널은 **geo.omarchy.org**(IP 도시 조회), **wttr.in**(현재 날씨),
**Open-Meteo**(`api.open-meteo.com` 예보, `geocoding-api.open-meteo.com` 도시
검색)에 실 외부 요청을 보낸다. 저장된 위치는 `omarchy-weather-location --set`
만이 `~/.local/state/omarchy/settings/weather.json`(업스트림 기본 경로)에 쓴다.
파일이 없으면 조회마다 geo.omarchy.org 로 IP 기반 도시를 추정하며 그 결과는 기록하지
않는다. 위젯을 끄려면 `~/.config/omarchy/shell.json` bar layout 에서
`omarchy.weather` 를 제거한다. 그 파일을 만들면 딥머지가 없다 — 패키지
기본값이 통째로 무시되고, `cachy-omarchy-doctor` 가 존재 시 WARN 한다
(`docs/RUNTIME_STARTUP.md`).

### 지원 범위

**`hyprland.lua` 설정만 지원한다.** `hyprland.conf` 는 지원하지 않는다 — Lua 를
실행하지 못해 바인딩·셸 자동 기동·Lua toggle 파일이 적용되지 않는다.
`cachy-omarchy-bindings` 와 `cachy-omarchy-init` 은 conf 만 있는 환경을 아무것도
쓰기 전에 거부하고 `cachy-omarchy-doctor` 는 FAIL 한다. 이는 노트북 뚜껑 동작을
지원한다는 뜻이 아니다. 이 오버레이는 upstream lid-switch 바인딩을 스테이징하지
않는다. 자세한 내용은 SPEC 의 "지원 계약" 절을 참고.

**conf 설정에서 업그레이드.** 이전 버전이 `hyprland.conf` 에 넣은 관리 블록은
사용자 사본 `~/.config/cachy-omarchy/hypr/bindings.conf` 를 source 하므로
업그레이드 직후에도 동작하지만 더는 아무도 관리하지 않는다(정본이 없어
`--force` 로 새로고침할 수 없다). `hyprland.lua` 로 옮기고
`cachy-omarchy-bindings` 를 다시 실행한 뒤, conf 의 블록과 `bindings.conf`
사본은 직접 지운다. `cachy-omarchy-doctor` 가 남은 블록을 WARN 한다. 도구는 두
파일을 수정하거나 지우지 않는다.

## 세션 생명주기

idle → screensaver → lock → wake 체인이 패키징돼 있다: idle 타이머가
스크린세이버를 띄우고, 뒤이은 타이머가 화면을 잠그면서 스크린세이버를 닫는다.
잠긴 동안 화면과 키보드 백라이트를 끄고(`off`), 깨어날 때 복원한다(`restore`). 이
제품에는 노트북 뚜껑 트리거가 없다 — 업스트림 뚜껑 스위치 바인딩
(`default/hypr/bindings/utilities.lua`)은 전혀 스테이징되지 않으므로, 이
빌드에서는 뚜껑을 닫아도 `omarchy-hyprland-monitor-clamshell`이 불리지
않는다. 이 헬퍼는 여전히 출하되고 여전히 닿기는 하지만, idle/lock 체인이
이미 부르는 `omarchy-system-wake` 경로를 통한 간접 도달일 뿐이다. 마찬가지로
`omarchy-brightness-keyboard`도 `off`/`restore`만 실제로 연결돼 있고,
`up`/`down`/`cycle`은 이 오버레이가 스테이징하지 않는 업스트림 미디어 키
(XF86Kbd*) 바인딩 전용이다.

스크린세이버는 별도 패키지 `cachy-omarchy-screensaver` 이고 셸 패키지가 이에
의존한다. 터미널도 `ttfx` 도 필요 없다. 화면에는
`~/.config/omarchy/branding/screensaver.txt` 의 글자를 그리고, 이 파일이 없으면 CACHYOS 를
그린다. 설치돼 있는 `ttfx` 는 더 이상 쓰지 않는다. 이 체인이 쓰는 clamshell/toggle seam 은
`hyprland.lua` 설정에서만 동작한다(`docs/RUNTIME_STARTUP.md` 참고).

### 절전 전 잠금

`omarchy-sleep-lock.service` 가 절전 직전에 세션을 잠근다. 메뉴·뚜껑·`systemctl suspend`
등 어떻게 절전하든 같다. 기본으로 켜져 있고, 설치나 업그레이드 뒤 다음 로그인부터
동작한다. 시간 안에(logind 기본값에서 약 4초) 잠그지 못하면 절전은 그대로 진행되고
잠기지 않았다는 긴급 알림이 남는다. 끄려면
`systemctl --user mask --now omarchy-sleep-lock.service` 를 실행한다.

**잠금 화면은 하나만 쓴다.** hyprlock 이 이미 잠근 세션은 그대로 둔다. 하지만 hypridle 이
Omarchy 와 동시에 hyprlock 을 띄우면 Omarchy 셸이 죽었다가 다시 뜬다. hypridle 이 실행
중이면 `cachy-omarchy-doctor` 가 경고한다.

복귀한 뒤 약 2초가 지나야 다시 잠글 준비가 된다. 그 안에 잠금을 풀고 또 절전하면 잠기지 않는다.

`omarchy-recover-internal-monitor.service` 도 기본으로 켜져 있다. 외부 모니터를 쓰며
노트북 화면을 꺼 둔 채 외부 모니터 없이 로그인하면 내장 화면을 다시 켠다.

## 기동 모델

셸은 systemd 유닛이 아니라 **Hyprland autostart**로 뜬다 — 업스트림 omarchy와 같은
모델이다. `bindings.lua`가 `hyprland.start` 이벤트(세션 시작 시 1회)에
업스트림 `omarchy-launch-shell`을 실행한다. 이 감독자는 Qt가 죽으면 셸을 다시
띄운다(분당 최대 5회). 수동 재시작은 `omarchy-restart-shell`이며 세션이 잠겨 있으면
거부한다. 셸이 답하지 않으면 Hyprland 가 잠기지 않았다고 확인해 줄 때만 진행하고,
종료 요청을 무시하는 셸은 강제 종료한다. 재시작하는 동안에는 화면의 정지 화상이 덮는다.

**업그레이드:** 기존 `~/.config/cachy-omarchy/hypr/bindings.lua` 는 `--force` 없이는
덮어쓰지 않는다. `cachy-omarchy-doctor` 가 SUPER+K 가 삭제된
`cachy-omarchy-keybindings` 를 부른다고 알리면 `cachy-omarchy-bindings --force` 를 실행한다.

**4.0.5 이하에서 바를 바꿔 쓰던 경우:** 4.5.0 은 `~/.config/omarchy/shell.json` 의
`bar.centerAnchor` 를 무시하고 가운데 그룹 전체를 중앙에 맞추므로 시계가 정중앙에서 밀릴 수
있다. 패키지는 사용자 파일을 고치지 않는다. 이전 모양을 유지하려면 가운데 그룹을 한 번
나눈다(원본은 `shell.json.bak` 에 남는다):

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

## 빌드와 설치

빌드는 핀된 업스트림 소스를 `build/omarchy` 에서 읽는다. 새로 클론했다면 한 번
준비한다: 스크린세이버 빌드에는 `rust`(cargo)와
`pkgconf` 도 필요하며, crate 는 빌드 중에 내려받는다.

```bash
source upstream.lock
git clone "$OMARCHY_REPOSITORY" build/omarchy
git -C build/omarchy checkout --detach "$OMARCHY_COMMIT"
```

그다음 빌드·테스트·설치·설정을 진행한다:

```bash
bin/build-packages           # 세 패키지 빌드 + 감사, 결과는 build/ 에
bin/test-packages            # build/ 아티팩트 대상 전체 스위트
bin/install-packages --install   # build/ 의 현재 세 파일을 sudo pacman -U
cachy-omarchy-init           # 최초 1회: 바인딩 + 사용자 상태 생성
```

빌드와 테스트에는 CachyOS/Arch 가 필요하지만 그래픽 세션은 필요 없다. 세션이
없으면 라이브 Wayland 테스트는 건너뛴다. 셸 실행과 라이브 검증에는 위 세션
요구사항이 필요하다.

최초 설정 뒤에는 로그아웃하고 uwsm 관리 Hyprland 세션으로 다시 로그인해
세션 환경과 셸 자동 기동을 적용한다. 그다음 진단을 실행한다. 다시 로그인하기
전에는 doctor 가 `OMARCHY_PATH` 부재를 FAIL 로 보고한다:

```bash
cachy-omarchy-doctor         # 세션·런타임·사용자 설정 진단
```

`cachy-omarchy-init` 은 첫 실행에서 잠금 화면도 설정한다. 업스트림
`omarchy-apply-lock` 헬퍼에 위임하며, 그 헬퍼가 `/etc/pam.d/omarchy-lock-password`
를 쓰기 때문에 sudo 를 묻는다. 이 PAM 서비스가 없으면 셸은 잠금을 거부하고
`omarchy-system-lock` 은 아무 일도 안 한 채 exit 0 이므로, 프롬프트를 건너뛰었다면
나중에 `omarchy-apply-lock` 을 직접 실행한다. `cachy-omarchy-doctor` 는 이
서비스의 부재를 FAIL 로 보고한다.

업스트림 추적:

```bash
bin/check-upstream           # 핀 대비 업스트림 변경 확인
bin/update-upstream          # 핀 갱신 + 재빌드 파이프라인
bin/rollback                 # 패키지마다 build/ 의 더 낮은 최신 아티팩트로 재설치
```

rollback 대상은 `build/` 에 있는 바로 아래 버전이며, 한 번도 설치한 적 없는
빌드일 수 있다. 다시 실행하면 한 단계씩 더 내려간다. 원치 않는 버전은 `build/`
에서 그 아티팩트를 지워 후보에서 뺀다. 셸이나 overlay 패키지가 설치돼 있지 않으면
rollback 전체가 실패한다. 스크린세이버는 설치돼 있을 때만 되돌린다. 끝난 뒤에는 `omarchy-restart-shell` 로 셸을
다시 시작한다. `omarchy-launch-shell` 채택(셸 4.0.4-6) 이전 버전으로 되돌렸다면
`cachy-omarchy-bindings --force` 를 다시 실행해 bindings 사본을 옛 패키지에 맞춘다.

0.x 빌드는 모든 아티팩트를 `~/.local/state/cachy-omarchy/`
(`validated-builds/`, `packages/`, `*.manifest`)에도 복사했다. 이제 그
디렉터리는 아무것도 읽지 않으므로, 공간이 필요하면 지워도 된다.

## 개발

```bash
./tests/test.sh              # 전체 테스트 (각 테스트는 격리 샌드박스 HOME에서 실행)
./tests/test.sh doctor       # 필터 실행
```

문서 지도:

- `SPEC.md` — 최종 권위 명세
- `UPSTREAM.md` — 업스트림 핀/추적 정책
- `docs/RUNTIME_STARTUP.md` — 기동·설정·공존·재시작 계약
- `docs/RUNTIME_DEPENDENCIES.md` — 의존성 정책과 클로저 감사 한계
- `docs/COMMAND_AUDIT.md` — 스테이징·적응·비활성 helper 목록
- `packages/cachy-omarchy-shell/PATCHES.md` — 유지하는 패치와 제거 조건

마일스톤 설계·구현 플랜은 비공개 개발 트리에 남겨 두고 이 저장소에는 담지 않는다.
공개 문서에서 설계 기록을 인용할 때는 파일명만 밝힌다.

## 알려진 한계

4.5.0 부터 업스트림은 스크린샷을 `omasnap` 으로 찍는데, 이 프로그램은 AUR 에만 있다
(`omasnap-bin`). 없으면 스크린샷 동작 전부와 클립보드 기록의 이미지 열기가 실패하며,
fallback 은 제공하지 않는다. 없으면 `cachy-omarchy-doctor` 가 경고한다. OCR·QR·화면 녹화는 이것을 쓰지 않는다.
메뉴에는 로케일이 이미 생성된 언어만 나온다. 로케일을 생성하는 헬퍼는
스테이징하지 않으므로 다른 로케일은 직접 생성한다(`/etc/locale.gen`, `locale-gen`).
업스트림 기본 dock 은 `folio`·`omacalc`·`omawrite`·`cliamp`·Game Vibes·코딩 에이전트도 고정하는데, 이 패키지에는
들어 있지 않다. 설치되지 않은 앱은 dock 에 나오지 않는다.
셸이 화면을 잠근 채 죽으면 새로 뜬 셸이 잠금을 이어받아 잠금 화면을 다시 띄운다
(`docs/RUNTIME_STARTUP.md` §26). 현재 핀은 자동 테스트 근거만 있고 전체 라이브 Wayland
인수 검증은 아직이다(`UPSTREAM.md` 참고). 릴리스 이력은 git 태그
(`git tag`)에 있다.

## 라이선스

MIT (`LICENSE`). 업스트림 Omarchy 또한 MIT.
