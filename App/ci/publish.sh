#!/bin/bash
# 이 Mac이 찍은 것과 기록을 자기 브랜치에 덮어쓴다. collect.sh가 모은다.
set -euo pipefail
BRANCH=${RESULTS:-captures}-$PART
cd "$(dirname "$0")/.."
mkdir -p out && cd out
for log in *.log; do [ ! -e "$log" ] || mv "$log" "${log%.log}$PART.log"; done
# 아주 큰 녹화가 있으면 올리는 데 시간이 다 가거나(5분), GitHub이 전부 거절한다(100MB).
find . -name "*.sb-*" -delete
find . -size +40M -delete
echo "$GITHUB_SHA" > commit.txt
git init -q -b "$BRANCH"
git add -A
git -c user.name=ci -c user.email=ci@users.noreply.github.com commit -q -m "캡처 $GITHUB_SHA"
git push -q -f "https://x-access-token:$TOKEN@github.com/$GITHUB_REPOSITORY.git" "$BRANCH"
