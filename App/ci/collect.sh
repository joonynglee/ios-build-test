#!/bin/bash
# 다섯 대의 결과를 한 브랜치에 덮어쓴다. 이 브랜치에는 최근 결과만 있다.
set -euo pipefail
BRANCH=${RESULTS:-captures}
URL="https://x-access-token:$TOKEN@github.com/$GITHUB_REPOSITORY.git"
OUT=$(mktemp -d) && cd "$OUT"
git init -q -b "$BRANCH"
for part in 1 2 3 4 5; do
  # 결과를 올리지 못한 Mac이 있으면 예전 커밋의 것이 남아 있으므로 섞지 않는다.
  git fetch -q --depth 1 "$URL" "$BRANCH-$part" || { echo "$part번 결과 없음" >> missing.log; continue; }
  if [ "$(git show FETCH_HEAD:commit.txt)" = "$GITHUB_SHA" ]; then
    git archive FETCH_HEAD | tar x
  else
    echo "$part번 결과 없음" >> missing.log
  fi
done
echo "$GITHUB_SHA" > commit.txt
git add -A
git -c user.name=ci -c user.email=ci@users.noreply.github.com commit -q -m "캡처 $GITHUB_SHA"
git push -q -f "$URL" "$BRANCH"
