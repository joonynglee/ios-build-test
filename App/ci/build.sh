#!/bin/bash
# 앱을 시뮬레이터용으로 빌드한다. 서명과 유료 가입이 필요 없다.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out

XCODEGEN_SHA=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
curl -sSfL --retry 4 --retry-all-errors -o "$RUNNER_TEMP/xcodegen.zip" \
  https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip
echo "$XCODEGEN_SHA  $RUNNER_TEMP/xcodegen.zip" | shasum -a 256 -c -
unzip -q "$RUNNER_TEMP/xcodegen.zip" -d "$RUNNER_TEMP"
"$RUNNER_TEMP/xcodegen/bin/xcodegen" generate

# 계정 없이 이 Mac에서만 통하는 서명("-")을 한다. 서명이 없으면 App Group 저장소를 열 수 없다.
# 시뮬레이터를 켜지 않은 상태에서 빌드한다. 켜 두면 Mac이 크게 느려진다.
if ! xcodebuild build-for-testing -project WalletApp.xcodeproj -scheme WalletApp -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$RUNNER_TEMP/derived" \
  ARCHS=arm64 CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= > out/build.log 2>&1; then
  grep -E "error:|fatal" out/build.log | sort -u | head -40 || true
  tail -20 out/build.log
  # 코드가 틀린 것이면 다시 돌려도 똑같다. plan.sh가 이 표시를 보고 다시 돌리지 않는다.
  if grep -qE "\.swift:[0-9]+:[0-9]+: error:" out/build.log; then touch out/compile_error.txt; fi
  exit 1
fi
grep -E "warning:" out/build.log | sort -u | head -20 || true
APP="$RUNNER_TEMP/derived/Build/Products/Debug-iphonesimulator/WalletApp.app"
if ls "$APP"/*.zip 2> /dev/null; then echo "앱에 zip이 들어갔다"; exit 1; fi
echo "빌드 성공. 앱 크기 $(du -sh "$APP" | cut -f1), 움직이는 그림 $(ls "$APP" | grep -cE '^(bulk|dust|god)[0-9]+(_idle)?\.png$')장"
