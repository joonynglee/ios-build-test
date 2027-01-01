#!/bin/bash
# 다시 돌릴 묶음을 고른다. 결과는 publish.sh가 각 브랜치의 result.txt에 적은 것을 본다.
#   Mac을 못 받았거나 중간에 사라짐 → 다시
#   한 번 실패 → 다시 (시뮬레이터가 가끔 멈춘다)
#   두 번 실패, 컴파일 오류 → 다시 돌려도 같으니 그만둔다
set -euo pipefail
URL="https://x-access-token:$TOKEN@github.com/$GITHUB_REPOSITORY.git"
cd "$(mktemp -d)" && git init -q
again=()
for part in 1 2 3 4 5; do
  id="" fails=0 status=""
  if git fetch -q --depth 1 "$URL" "$RESULTS-$part" 2> /dev/null; then
    read -r id fails status <<< "$(git show FETCH_HEAD:result.txt 2> /dev/null || true)"
  fi
  if [ "$id" != "$GITHUB_RUN_ID-$GITHUB_RUN_ATTEMPT" ]; then
    echo "$part번: Mac을 못 받았다. 다시 돌린다."
    again+=("$part")
  elif [ "$status" = failure ] && [ "$fails" -lt 2 ]; then
    echo "$part번: 한 번 실패했다. 다시 돌린다."
    again+=("$part")
  else
    echo "$part번: $status"
  fi
done
echo "parts=[$(IFS=,; echo "${again[*]-}")]" | tee -a "$GITHUB_OUTPUT"
