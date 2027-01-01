#!/bin/bash
# 다섯 묶음의 결과를 한 브랜치에 덮어쓰고, 전체가 통과인지 여기서만 정한다. 이 브랜치에는 최근 결과만 있다.
set -euo pipefail
URL="https://x-access-token:$TOKEN@github.com/$GITHUB_REPOSITORY.git"
OUT=$(mktemp -d) && cd "$OUT"
git init -q -b "$RESULTS"
bad=0
say() { echo "$1" | tee -a "$2"; }
for part in 1 2 3 4 5; do
  id="" fails=0 status=""
  if git fetch -q --depth 1 "$URL" "$RESULTS-$part" 2> /dev/null; then
    read -r id fails status <<< "$(git show FETCH_HEAD:result.txt 2> /dev/null || true)"
  fi
  # 결과를 올리지 못한 Mac이 있으면 예전 실행의 것이 남아 있으므로 섞지 않는다.
  if [ "$id" != "$GITHUB_RUN_ID-$GITHUB_RUN_ATTEMPT" ]; then
    say "$part번 결과 없음. GitHub이 Mac을 주지 않았다." missing.log
    echo "::error::$part번: GitHub이 Mac을 주지 않아 못 돌렸다. 앱 문제가 아니다."
    bad=1
    continue
  fi
  git archive FETCH_HEAD | tar x
  case "$status" in
    success) [ "$fails" = 0 ] || say "$part번은 한 번 실패한 뒤 다시 돌려서 통과했다." retried.log ;;
    compile_error) echo "::error::$part번: 컴파일 오류"; bad=1 ;;
    *) echo "::error::$part번: $fails번 돌려서 모두 실패했다. uitest$part.log를 본다."; bad=1 ;;
  esac
done
# tools/mac.py가 이 한 단어로 통과인지 본다.
[ $bad = 0 ] && echo success > result.txt || echo failure > result.txt
echo "$GITHUB_SHA" > commit.txt
git add -A
git -c user.name=ci -c user.email=ci@users.noreply.github.com commit -q -m "캡처 $GITHUB_SHA"
git push -q -f "$URL" "$RESULTS"
exit $bad
