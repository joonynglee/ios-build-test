#!/bin/bash
# 시뮬레이터에 앱을 넣고 상태마다 화면을 찍고, UI 테스트가 버튼을 누르는 동안 움직임을 녹화한다.
set -euo pipefail
cd "$(dirname "$0")/.."
exec > >(tee out/capture.log) 2>&1

APP="$RUNNER_TEMP/derived/Build/Products/Debug-iphonesimulator/WalletApp.app"
RUNTIME=com.apple.CoreSimulator.SimRuntime.${SIM_IOS:-iOS-27-2}
# macOS에는 timeout 명령이 없다.
limit() { local s=$1; shift; perl -e 'alarm shift; exec @ARGV or die' "$s" "$@"; }
step() { echo "[$(date +%H:%M:%S)] $*"; }

BUNDLE=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Info.plist")

# 시뮬레이터를 켜고 앱을 넣는다.
boot() {
  step "켜는 중"
  limit 420 xcrun simctl bootstatus "$UDID" -b > /dev/null
  step "켜짐"
  limit 180 xcrun simctl install "$UDID" "$APP"
  step "앱 설치"
  # 막 켠 직후에는 느려서 실패한다. 앱을 넣은 뒤에 한다.
  limit 60 xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState discharging --batteryLevel 100 --cellularMode active --cellularBars 4 || true
}
# 이름, 밝기, 예시, 앱에 더 넘길 것. 한 화면이 안 되면 까닭을 남기고 다음으로 넘어간다.
shot() {
  local ok=1
  limit 60 xcrun simctl ui "$UDID" appearance "$2" || ok=0
  [ $ok = 0 ] || limit 90 xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" -sample "$3" "${@:4}" > /dev/null || ok=0
  if [ $ok = 1 ]; then
    sleep "$WAIT"
    limit 60 xcrun simctl io "$UDID" screenshot --type=png "out/$1.png" > /dev/null 2>&1 || ok=0
  fi
  if [ $ok = 1 ]; then step "$1"; return 0; fi
  step "$1 실패"
  UI_FAILED=1
  top -l 1 -n 8 -o cpu -stats pid,command,cpu,mem > "out/stuck_$1_top.txt" || true
  for pid in $(pgrep -x WalletApp); do limit 30 sample "$pid" 2 -file "out/stuck_$1_$pid.txt" > /dev/null 2>&1 || true; done
  pkill -9 -x WalletApp || true
  sleep 10
}
text_size() { limit 60 xcrun simctl ui "$UDID" content_size "$1"; }

# 녹화. 테스트가 REC 폴더에 "이름.start"와 "이름.stop"을 만들면 그 사이를 찍는다(UITests/Support.swift).
REC=/private/tmp/wallet-recording
record_when_asked() {
  local start name pid
  while true; do
    for start in "$REC"/*.start; do
      [ -e "$start" ] || continue
      name=$(basename "$start" .start)
      rm "$start"
      # 뒤에서 도는 명령은 INT 신호를 무시하도록 켜지므로 되돌린다. 멈추지 않으면 150초 뒤에 끝낸다.
      perl -e '$SIG{INT}="DEFAULT"; alarm 150; exec @ARGV or die' \
        xcrun simctl io "$UDID" recordVideo --codec h264 --force "out/$name.mp4" 2> "$REC/$name.log" &
      pid=$!
      for _ in $(seq 150); do grep -q "Recording started" "$REC/$name.log" && break; sleep 0.1; done
      touch "$REC/$name.recording"
      while [ ! -e "$REC/$name.stop" ] && kill -0 $pid 2> /dev/null; do sleep 0.1; done
      kill -INT $pid 2> /dev/null || true
      wait $pid || true
      touch "$REC/$name.saved"
    done
    sleep 0.1
  done
}
# UI 테스트에 넘길 것
ui_tests() {
  limit 600 xcodebuild test-without-building -xctestrun "$(ls "$RUNNER_TEMP"/derived/Build/Products/*.xctestrun)" \
    -destination "id=$UDID" -parallel-testing-enabled NO "$@" >> out/uitest.log 2>&1 || UI_FAILED=1
  grep -E "^Test Case .*(passed|failed)|error:" out/uitest.log | sort -u || true
  step "UI 테스트"
}

# 그림과 같은 크기(393×852)인 iPhone 16. 만들 수 없으면 iPhone 17(402×874).
UDID=$(limit 120 xcrun simctl create shot "iPhone 16" "$RUNTIME") && step "iPhone 16" ||
  { UDID=$(limit 120 xcrun simctl create shot "iPhone 17" "$RUNTIME"); step "iPhone 17"; }
boot
# 새 시뮬레이터에서 글자판을 처음 열 때 나오는 설명을 끈다.
for domain in com.apple.Preferences com.apple.keyboard.preferences; do
  limit 60 xcrun simctl spawn "$UDID" defaults write $domain DidShowContinuousPathIntroduction -bool true
done
UI_FAILED=0
rm -rf "$REC" && mkdir -p "$REC"
record_when_asked &
RECORDER=$!
# 공유 화면을 다크 모드와 큰 글자로 찍는다. ShareTests의 앞 테스트가 끝난 뒤에 부른다.
share_looks() {
  limit 60 xcrun simctl ui "$UDID" appearance dark
  TEST_RUNNER_SHARE_LOOK=dark ui_tests -only-testing:WalletUITests/ShareTests/test3Appearance
  limit 60 xcrun simctl ui "$UDID" appearance light
  text_size accessibility-large
  TEST_RUNNER_SHARE_LOOK=large ui_tests -only-testing:WalletUITests/ShareTests/test3Appearance
  text_size large
}
# 끝낼 때 한 번 부른다.
finish() {
  [ -z "${GUARD:-}" ] || kill $GUARD || true
  kill $RECORDER || true
  cp "$REC"/*.png "$REC"/*.txt out/ || true
  if [ "$UI_FAILED" != 0 ]; then
    # 공유 화면은 따로 도는 프로그램이라 기록도 따로 남긴다.
    limit 90 xcrun simctl spawn "$UDID" log show --last 15m --style compact \
      --predicate 'process == "WalletShare" AND messageType >= 16' | tail -200 > out/share.log || true
    cp ~/Library/Logs/DiagnosticReports/WalletShare* out/ || true
  fi
  [ "$UI_FAILED" = 0 ] || { echo "UI 테스트 실패. uitest.log를 본다"; exit 1; }
}
missing_looks() {
  shot missing_dark dark buy -open missing -amount 35800
  shot settings_missing light buy -open settings
  text_size accessibility-large
  shot missing_large light buy -open missing -amount 35800
  text_size large
}
# 내역 그래프: 달의 처음과 끝, 점선 글자가 아래로 가거나 빠질 때, 다른 시작일과 통화.
history_looks() {
  shot history light history -open history
  shot history_dark dark history -open history
  shot history_second_day light secondday -open history
  shot history_last_week light lastweek -open history
  shot history_last_day light lastday -open history
  shot history_goal light goal -open history
  shot history_start_day light payday -open history
  shot history_empty_month light empty -open history
  text_size accessibility-large
  shot history_large light history -open history
  text_size large
}
# 새 디자인의 시안(docs/screens/v2)과 나란히 비교할 화면. 예시의 금액도 시안과 같다.
new_looks() {
  shot home light godreport
  shot home_over light over
  shot home_many light dust
  shot home_empty light bulkstart
  shot home_no_budget light nobudget
  shot before_buy light godreport -open buy -amount 780
  shot before_buy_over light report -open buy -amount 2980
  shot before_buy_month light dust -open buy -amount 61100
  shot before_buy_no_budget light nobudget -open buy -amount 0
  shot history light report -open history
  shot history_list light report -open history -list YES
  shot report light report -open history -report YES
  shot report_end light report -open history -report YES -ago 1 -bottom YES
  shot history_empty light empty -open history -list YES
  shot add light godreport -open add -amount 1200
  shot add_max light over -open add -amount 9999999
  shot currency_add light currency -open add -currency KRW -amount 50000
  shot currency_before_buy light currency -open buy -currency USD -amount 12.50
  shot pick light first -pick god
  shot budget light dust -open budget -amount 90000
  shot goal light goal -open goal
  shot goal_new light buy -open newgoal -amount 60000
  shot recurring light payday -open recurring
  shot start_day light buy -open startday
  shot settings light godreport -open settings
  shot missing light buy -open missing -amount 35800
  shot home_bottom light goal -bottom YES
  text_size accessibility-large
  shot home_large light over
  shot before_buy_large light buy -open buy -amount 1600
  shot add_large light dust -open add -amount 1200
  shot history_large light history -open history
  text_size large
}
# 커밋 제목에 [고친 것만]이 있으면 고친 화면의 테스트와 사진 몇 장만 하고 끝낸다. 할 것은 그때그때 바꾼다.
if [ "${CHANGED_ONLY:-false}" = true ]; then
  # 어디선가 멈춰도 결과를 볼 수 있게, 20분이 지나면 그때까지 찍은 것만 남기고 끝낸다. screens.yml의 27분보다 짧아야 한다.
  (sleep 1200; cp "$REC"/*.png out/; echo "시간이 다 돼서 그만둔다" >> out/capture.log; kill $$) > /dev/null 2>&1 &
  GUARD=$!
  WAIT=6
  new_looks
  finish
  exit 0
fi
# 가장 중요한 녹화를 먼저 한다.
ui_tests -only-testing:WalletUITests/EntryTests
# 기록이 App Group 폴더에 저장됐는지.
ls -l "$(limit 60 xcrun simctl get_app_container "$UDID" "$BUNDLE" group.app.wallet)" || UI_FAILED=1
ui_tests -only-testing:WalletUITests/HistoryTests
ui_tests -only-testing:WalletUITests/CurrencyTests
ui_tests -only-testing:WalletUITests/GoalTests
ui_tests -only-testing:WalletUITests/RecurringTests
ui_tests -only-testing:WalletUITests/ReportTests
ui_tests -only-testing:WalletUITests/MissingTests
ui_tests -only-testing:WalletUITests/NoticeTests
ui_tests -only-testing:WalletUITests/ShareTests -skip-testing:WalletUITests/ShareTests/test3Appearance
share_looks
ui_tests -only-testing:WalletUITests/CompanionTests
WAIT=6
missing_looks
shot goal_dark dark goal -open goal
shot home_goal_dark dark goal
shot goal_late light goallate -open goal
shot home_goal_late light goallate
shot goal_done light goaldone -open goal
shot home_goal_done light goaldone
shot settings_goal light goal -open settings
text_size accessibility-large
shot goal_large light goal -open goal
shot home_goal_large light goal
text_size large
limit 60 xcrun simctl ui "$UDID" appearance light
# 커밋 제목에 [기록만]이 있으면 여기서 끝낸다. 화면이 바뀌지 않았을 때 Mac 시간을 아낀다.
if [ "${RECORDS_ONLY:-false}" = true ]; then
  finish
  exit 0
fi
ui_tests -only-testing:WalletUITests/MotionTests -skip-testing:WalletUITests/MotionTests/test7ReduceMotion
limit 60 xcrun simctl spawn "$UDID" defaults write com.apple.Accessibility ReduceMotionEnabled -bool true
ui_tests -only-testing:WalletUITests/MotionTests/test7ReduceMotion
limit 60 xcrun simctl spawn "$UDID" defaults delete com.apple.Accessibility ReduceMotionEnabled
kill $RECORDER || true
cp "$REC"/*.png out/ || true

WAIT=6
shot currency_add light currency -open add -currency KRW -amount 50000
shot currency_add_long light currency -open add -currency CNY -amount 9999999.99
shot currency_before_buy light currency -open buy -currency USD -amount 12.50
shot currency_before_buy_dark dark currency -open buy -currency USD -amount 12.50
shot currency_list light currency -open history -list YES
shot currency_won light won
shot currency_won_calendar light won -open history
text_size accessibility-large
shot currency_add_large light currency -open add -currency KRW -amount 50000
shot currency_before_buy_large light currency -open buy -currency USD -amount 12.50
text_size large
WAIT=8
shot home_bulk light bulk
WAIT=6
shot home_dust light dust
shot home_over light over
shot home_dark dark dust
shot home_bottom light over -bottom YES
shot home_no_budget light nobudget
shot before_buy light buy -open buy -amount 1600
shot before_buy_over light buy -open buy -amount 61100
shot before_buy_last_day light lastday -open buy -amount 1600
shot before_buy_no_budget light nobudget -open buy -amount 0
shot before_buy_dark dark buy -open buy -amount 1600
shot before_buy_zero_dark dark over -open buy -amount 0
shot before_buy_max light over -open buy -amount 9999999
shot before_buy_dust5 light dust -open buy -amount 5000
shot before_buy_over_dark dark buy -open buy -amount 61100
history_looks
shot history_list light history -open history -list YES
shot report light report -open history -report YES
shot report_past_month_end light report -open history -report YES -ago 1 -bottom YES
shot report_dark_end dark godreport -open history -report YES -ago 1 -bottom YES
shot report_empty light empty -open history -report YES
shot pick light first -pick dust
shot pick_dark dark first
shot settings light dust -open settings
shot settings_dark dark dust -open settings
shot budget light dust -open budget -amount 90000
shot add_dark dark dust -open add -amount 1200
shot add_max light over -open add -amount 9999999
text_size accessibility-large
shot add_large light dust -open add -amount 1200
shot history_list_large light history -open history -list YES
shot settings_large light dust -open settings
shot home_large light over
shot before_buy_large light buy -open buy -amount 61100
shot before_buy_large_dust light dust -open buy -amount 0
text_size accessibility-extra-extra-extra-large
shot add_largest light dust -open add -amount 1200
shot history_largest light history -open history
shot budget_largest light nobudget -open budget -amount 90000
shot before_buy_largest light buy -open buy -amount 1600
shot before_buy_no_budget_largest light nobudget -open buy -amount 0

# 가장 작은 화면(375×667). 만들 수 없으면 건너뛴다.
limit 60 xcrun simctl shutdown "$UDID"
if UDID=$(limit 120 xcrun simctl create small "iPhone SE (3rd generation)" "$RUNTIME"); then
  boot
  WAIT=20
  shot before_buy_small light buy -open buy -amount 1600
  WAIT=6
  shot before_buy_small_over light buy -open buy -amount 61100
  shot before_buy_small_god light over -open buy -amount 61100
  shot before_buy_small_dust light dust -open buy -amount 0
  shot home_small light bulk
  shot add_small light dust -open add -amount 1200
  shot history_small light history -open history
  shot budget_small light nobudget -open budget -amount 90000
else
  step "iPhone SE는 만들 수 없음"
fi
[ "$UI_FAILED" = 0 ] || { echo "UI 테스트 실패. uitest.log를 본다"; exit 1; }
