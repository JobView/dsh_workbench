#!/usr/bin/env bash
# 上游巡检：看 weiwenhao/dudu 有没有新东西，并报一遍我们自己的分叉规模。
#
#   scripts/workbench/upstream-report.sh            巡检（只读，不动任何分支）
#   scripts/workbench/upstream-report.sh --files    额外列出每个新提交碰到的文件
#   scripts/workbench/upstream-report.sh --accept   复核后把基线 mirror/upstream 推到上游最新的已发布提交
#
# 看两条线：
#   已发布线 upstream/main（镜像到本地 mirror/upstream，作为我们合并的基线）
#   开发线   upstream/releases/<最新>（上游还没发布的在途改动，只参考，不直接合）
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"

upstream="${UPSTREAM_REMOTE:-upstream}"
base="${BASE_REF:-mirror/upstream}"

accept=0
show_files=0
for arg in "$@"; do
  case "$arg" in
    --accept) accept=1 ;;
    --files) show_files=1 ;;
    -h|--help) sed -n "2,12p" "$0" | sed "s/^# \{0,1\}//"; exit 0 ;;
    *) echo "未知参数：${arg}（--accept | --files | --help）" >&2; exit 2 ;;
  esac
done

git rev-parse --verify --quiet "$base" >/dev/null || { echo "找不到基线分支 $base" >&2; exit 1; }

echo "== 拉取上游 =="
fetched=0
fetch_out=""
for attempt in 1 2 3; do
  if fetch_out="$(git fetch --prune --tags "$upstream" 2>&1)"; then fetched=1; break; fi
  if [ "$attempt" -lt 3 ]; then sleep 1; fi
done
if [ "$fetched" -ne 1 ]; then
  printf "%s\n" "$fetch_out" >&2
  echo "拉取 $upstream 失败（已试 3 次）：看上面的 git 报错，或 git remote -v 检查地址" >&2
  exit 1
fi

released="$upstream/main"
open_release="$(git for-each-ref --sort=-version:refname --format="%(refname:short)" "refs/remotes/$upstream/releases/" | head -1)"

list_commits() { git --no-pager log --date=short --format="  %h %ad %s" "$1"; }
dirs_of() { git --no-pager diff --name-only "$1" "$2" | cut -d/ -f1,2 | sort | uniq -c | sort -rn | head -10 | sed "s/^/  /"; }

echo
echo "== 已发布线：$released =="
echo "基线 $base @ $(git rev-parse --short "$base")；$released @ $(git rev-parse --short "$released")"
new_count="$(git rev-list --count "$base..$released")"
if [ "$new_count" -eq 0 ]; then
  echo "没有新提交（上游还没有新的发布）。"
else
  echo "有 $new_count 个新提交："
  list_commits "$base..$released"
  echo "规模：$(git --no-pager diff --shortstat "$base..$released")"
  echo "改到的目录："
  dirs_of "$base" "$released"
  if [ "$show_files" -eq 1 ]; then
    echo "逐个提交的文件："
    git --no-pager log --date=short --format="%h %s" --name-only "$base..$released" | sed "s/^/  /"
  fi
fi

if [ -n "$open_release" ]; then
  pending="$(git rev-list --count "$released..$open_release")"
  content="$(git --no-pager diff --shortstat "$released" "$open_release")"
  echo
  echo "== 开发线：${open_release}（尚未发布）=="
  if [ "$pending" -eq 0 ]; then
    echo "与 $released 同步，没有在途提交。"
  elif [ -z "$content" ]; then
    echo "有 $pending 个不同历史的提交，但内容与 $released 一致（已被 squash 进 main），没有在途改动。"
  else
    echo "比已发布的多 $pending 个提交，内容也有变化（先只看不改，等它发布再合）："
    list_commits "$released..$open_release"
    echo "规模：$content"
    echo "改到的目录："
    dirs_of "$released" "$open_release"
  fi
fi

echo
echo "== 我们的分叉 =="
ahead="$(git rev-list --count "$base..HEAD" 2>/dev/null || echo 0)"
echo "HEAD 相对基线：$ahead 个提交"
if [ "$ahead" -gt 0 ]; then git --no-pager diff --stat "$base..HEAD" | tail -5; fi
echo "工作区未提交：$(git status --porcelain | wc -l | tr -d " ") 个文件"

if [ "$accept" -eq 1 ]; then
  echo
  if [ "$new_count" -eq 0 ]; then
    echo "--accept：基线已经是最新，无需移动。"
  else
    git branch -f "$base" "$released"
    echo "--accept：基线已移动到 $(git rev-parse --short "$base")。"
    echo "记得把这次同步记进 docs/workbench/upstream-sync.md 的台账。"
  fi
fi
