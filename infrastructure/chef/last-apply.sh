#!/usr/bin/env bash
# 打印本次 apply 的 --since：main 上最后一次成功 apply 的提交（为空则调用方用 event.before）。
# 本次提交已被那次 apply 覆盖时退出 3，调用方跳过，免得旧 lock 覆盖新状态；其他失败照常报错。
set -euo pipefail
# curl + REST 而不是 gh：converge-run 跑在 homelab ARC runner 上，没有 gh。
last="$(curl -fsS --retry 3 --retry-all-errors -H "Authorization: Bearer ${GH_TOKEN}" \
  "${GITHUB_API_URL}/repos/${GITHUB_REPOSITORY}/actions/workflows/chef.yml/runs?branch=main&event=push&status=success&per_page=1" |
  jq -r '.workflow_runs[0].head_sha // empty')"
if [ -z "$last" ] || ! git cat-file -e "${last}^{commit}" 2>/dev/null; then
  exit 0
fi
if git merge-base --is-ancestor "$GITHUB_SHA" "$last"; then
  echo "skip: ${GITHUB_SHA} 已由 ${last} 的 apply 覆盖" >&2
  exit 3
fi
echo "$last"
