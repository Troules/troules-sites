#!/usr/bin/env bash
# Prints which workspace packages a change affects, so CI only lints, builds, tests and audits those (ADR 0012).
# Usage: scripts/affected.sh [base-ref]   (default HEAD^1: in a PR's merge commit, the base branch as it is now)
# Output (also appended to $GITHUB_OUTPUT when set):
#   any=true|false                      false: nothing to lint, build or test (docs-only change)
#   filters=--filter=./apps/blog ...    turbo filters for lint/typecheck/test/build (empty = whole repo)
#   apps=blog wf-trade-helper           affected app folders under apps/, for e2e and Lighthouse
# Turbo's `...[base]` already follows the package graph (a change to packages/ui affects every app using it) and
# treats the root package.json, lockfile and turbo.json as global. Files outside any package (CI, scripts/,
# lighthouserc.json, .prettierrc.json, …) are invisible to it, so any of those forces the full run here.
set -euo pipefail
cd "$(dirname "$0")/.."
base="${1:-HEAD^1}"

# Paths that can't change a build, a test or a page.
harmless='^(docs/|\.changeset/|skills/|\.claude/|[^/]+\.md$|LICENSE$|skills-lock\.json$)'

files=$(git diff --name-only "$base" HEAD)
outside=$(echo "$files" | grep -vE '^(apps|packages)/' | grep -vE "$harmless" | grep -v '^$' || true)

if [ -n "$outside" ]; then
  all=true
  echo "Files outside apps/ and packages/ changed, checking everything:" >&2
  echo "$outside" | sed 's/^/  /' >&2
  pkgs=$(pnpm --silent turbo ls --output=json | jq -r '.packages.items[].path')
else
  all=false
  pkgs=$(pnpm --silent turbo ls --filter="...[$base]" --output=json | jq -r '.packages.items[].path')
fi

filters=""
apps=""
for p in $pkgs; do
  filters+="--filter=./$p "
  case "$p" in apps/*) apps+="${p#apps/} " ;; esac
done
any=false
[ -n "$pkgs" ] && any=true
# Everything affected: no filter at all, so turbo runs exactly what it ran before this script existed.
[ "$all" = true ] && filters=""

out="any=$any
filters=${filters% }
apps=${apps% }"
echo "$out"
[ -n "${GITHUB_OUTPUT:-}" ] && echo "$out" >>"$GITHUB_OUTPUT"
exit 0
