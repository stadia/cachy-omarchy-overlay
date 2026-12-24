#!/usr/bin/env bash
# omarchy-weather-location / -status 는 실 외부 서비스를 치지 않고, IP 조회는
# weather.json 을 쓰지 않는다. 패널 QML 은 Open-Meteo 도 부른다.
set -uo pipefail
REPO_ROOT="${REPO_ROOT:?}"
source "$REPO_ROOT/tests/lib/assert.sh"

src=${COO_OMARCHY_GIT:-$REPO_ROOT/build/omarchy}
[[ -d $src/bin ]] || { echo "skip: 업스트림 클론 없음"; exit 0; }

stage=$COO_TEST_SANDBOX/pkg
bash "$REPO_ROOT/packages/cachy-omarchy-shell/stage-upstream.sh" "$src" "$stage" \
  "$REPO_ROOT/overlay/defaults"
bin="$stage/usr/share/cachy-omarchy/upstream/bin"
export OMARCHY_PATH="$stage/usr/share/cachy-omarchy/upstream"
assert_file_exists "$bin/omarchy-weather-location" "스테이징: omarchy-weather-location"
assert_file_exists "$bin/omarchy-weather-status" "스테이징: omarchy-weather-status"

fake=$COO_TEST_SANDBOX/fake-bin
mkdir -p "$fake"
export COO_CURL_LOG=$COO_TEST_SANDBOX/curl.log
: >"$COO_CURL_LOG"

cat >"$fake/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${COO_CURL_LOG:?}"
url=
for arg in "$@"; do
  [[ $arg == https://* ]] && url=$arg
done
case $url in
  https://geo.omarchy.org/) printf '{"name":"Seoul","latitude":37.5,"longitude":127.0}\n' ;;
  *'wttr.in/'*'format=%t|'*) printf '+21°C|11km/h\n' ;;
  *)
    printf 'unexpected curl url: %s\n' "$url" >&2
    exit 1
    ;;
esac
EOF
chmod +x "$fake/curl"

loc_file=$HOME/.local/state/omarchy/settings/weather.json
rm -rf "$HOME/.local/state/omarchy"
: >"$COO_CURL_LOG"

out=$(PATH="$fake:$bin:$PATH" "$bin/omarchy-weather-location")
assert_eq "$out" "Seoul" "인자 없는 조회는 IP 도시명을 stdout 에만 낸다"
if [[ -e $loc_file ]]; then wrote=1; else wrote=0; fi
assert_eq "$wrote" "0" "IP 조회는 weather.json 을 만들지 않는다"
assert_contains "$(cat "$COO_CURL_LOG")" "https://geo.omarchy.org/" "IP 조회는 geo.omarchy.org 를 친다 (4.5.0)"
assert_eq "$(wc -l <"$COO_CURL_LOG")" "1" "IP 조회는 요청 한 번이다"

PATH="$fake:$bin:$PATH" "$bin/omarchy-weather-location" --set "Malibu" "34.02577,-118.7804"
assert_file_exists "$loc_file" "--set 은 weather.json 을 만든다"
assert_eq "$(jq -c . "$loc_file")" '{"name":"Malibu","latitude":34.02577,"longitude":-118.7804}' \
  "--set 은 name+좌표 JSON 을 쓴다"

: >"$COO_CURL_LOG"
out=$(PATH="$fake:$bin:$PATH" "$bin/omarchy-weather-location")
assert_eq "$out" "Malibu" "저장된 이름은 curl 없이 반환한다"
if [[ -s $COO_CURL_LOG ]]; then curled=1; else curled=0; fi
assert_eq "$curled" "0" "저장된 위치가 있으면 IP 조회를 다시 치지 않는다"

PATH="$fake:$bin:$PATH" "$bin/omarchy-weather-location" --clear
if [[ -e $loc_file ]]; then left=1; else left=0; fi
assert_eq "$left" "0" "--clear 는 weather.json 을 지운다"

: >"$COO_CURL_LOG"
out=$(PATH="$fake:$bin:$PATH" "$bin/omarchy-weather-status")
assert_eq "$out" "Seoul  ·  Temp 21°C  ·  Wind 11km/h" \
  "weather-status 는 location+wttr 온도/풍속 문자열을 만든다"

qml="$stage/usr/share/cachy-omarchy/upstream/shell/plugins/panels/weather/Panel.qml"
assert_file_exists "$qml" "weather 패널 QML 스테이징"
panel=$(cat "$qml")
assert_contains "$panel" "https://api.open-meteo.com/v1/forecast" \
  "패널은 Open-Meteo forecast 를 요청한다"
assert_contains "$panel" "https://geocoding-api.open-meteo.com/v1/search" \
  "패널은 Open-Meteo geocoding 을 요청한다"
assert_contains "$panel" "https://wttr.in/" "패널은 wttr.in 도 요청한다"

exit "$ASSERT_FAILURES"
