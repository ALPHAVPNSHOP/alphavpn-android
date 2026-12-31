#!/usr/bin/env bash
# Session-start hook: сообщает ветку, HEAD и текущую задачу.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" 2>/dev/null || exit 0

branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo unknown)"
head="$(git rev-parse --short HEAD 2>/dev/null || echo none)"
repo="$(git config --get remote.origin.url 2>/dev/null | sed 's|.*/||; s|\.git$||')"
[ -z "$repo" ] && repo="$(basename "$ROOT")"

task="$(grep -m1 '^- \[ \]' IMPLEMENTATION_PLAN.md 2>/dev/null | sed 's/^- \[ \] //')"
[ -z "$task" ] && task="все пункты плана отмечены, см. IMPLEMENTATION_PLAN.md"

clean="$(printf '%s' "$task" | tr -d '"\\' | tr '\n' ' ')"
printf '{"additionalContext":"Репозиторий %s, ветка %s (%s). Прочитай AGENTS.md, HANDOFF.md, IMPLEMENTATION_PLAN.md, BLOCKERS.md. Текущая задача: %s"}\n' \
  "$repo" "$branch" "$head" "$clean"

exit 0
