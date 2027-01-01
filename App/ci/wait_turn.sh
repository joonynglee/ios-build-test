#!/bin/bash
# 먼저 시작한 Mac 작업(iOS 26이나 27)이 끝날 때까지 기다린다.
# 한 계정은 Mac을 다섯 대까지만 쓴다. 겹치면 뒤의 것은 자리를 못 받고, GitHub이 15분 뒤에 실패로 끝낸다.
set -uo pipefail
for _ in $(seq 240); do
  busy=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs?per_page=40" --jq \
    "[.workflow_runs[] | select(.id < $GITHUB_RUN_ID and .status != \"completed\" and (.path | contains(\"screens\")))] | length") || busy="?"
  [ "$busy" != 0 ] || { echo "차례가 됐다"; exit 0; }
  echo "[$(date +%H:%M:%S)] 앞선 작업 $busy개"
  sleep 30
done
echo "두 시간을 기다렸다. 그냥 시작한다."
