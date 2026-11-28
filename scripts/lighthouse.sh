#!/usr/bin/env bash
# Runs Lighthouse against the production builds of the apps (run `pnpm build` first) and enforces the budgets in
# lighthouserc.json. Uses Playwright's Chromium so CI doesn't need a second browser.
# APPS="blog index" limits the run to those apps (CI passes the affected ones, ADR 0012); default: every app.
set -euo pipefail
cd "$(dirname "$0")/.."
declare -A ports=([index]=3100 [blog]=3200 [wf-trade-helper]=3300 [papy-eydoux]=3400)
apps=(${APPS:-${!ports[@]}})

pids=()
trap 'kill "${pids[@]}" 2>/dev/null || true' EXIT
for app in "${apps[@]}"; do
  [ -n "${ports[$app]:-}" ] || { echo "lighthouse.sh: unknown app '$app' (add its port here)" >&2; exit 1; }
  (cd "apps/$app" && exec pnpm start -p "${ports[$app]}" >/dev/null 2>&1) & pids+=($!)
done
for app in "${apps[@]}"; do
  for _ in $(seq 1 60); do curl -fs -o /dev/null "http://localhost:${ports[$app]}/" && break; sleep 0.5; done
done

# The lighthouserc.json URLs whose port belongs to a selected app.
selected=$(for app in "${apps[@]}"; do echo "${ports[$app]}"; done)
urls=$(SELECTED="$selected" node -e '
  const ports = new Set(process.env.SELECTED.split("\n"));
  const urls = require("./lighthouserc.json").ci.collect.url.filter((u) => ports.has(new URL(u).port));
  console.log(urls.join("\n"));')
[ -n "$urls" ] || { echo "lighthouse.sh: no lighthouserc.json URL for: ${apps[*]}" >&2; exit 1; }

# Warm up like a CDN would: render each page once and request every optimized image it references,
# so the measurement isn't dominated by first-request image resizing (cached at the edge on Vercel).
for url in $urls; do
  origin=$(echo "$url" | grep -oE '^https?://[^/]+')
  for img in $(curl -fs "$url" | grep -oE '/_next/image\?[^" ]+' | sed 's/&amp;/\&/g' | sort -u); do
    curl -fs -o /dev/null "$origin$img" || true
  done
done
CHROME_PATH=$(cd apps/index && node -e 'console.log(require("@playwright/test").chromium.executablePath())')
export CHROME_PATH
url_args=()
for url in $urls; do url_args+=("--url=$url"); done
pnpm exec lhci collect "${url_args[@]}" && pnpm exec lhci assert && pnpm exec lhci upload
