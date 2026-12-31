#!/bin/bash
# 캡처와 기록을 captures 브랜치에 덮어쓴다. 이 브랜치에는 최근 결과만 있다.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out && cd out
echo "$GITHUB_SHA" > commit.txt
git init -q -b captures
git add -A
git -c user.name=ci -c user.email=ci@users.noreply.github.com commit -q -m "캡처 $GITHUB_SHA"
git push -q -f "https://x-access-token:$TOKEN@github.com/$GITHUB_REPOSITORY.git" captures
