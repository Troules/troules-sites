# 0012. PR CI checks only the apps a change affects

- Status: accepted
- Date: 2026-11-28

## Context

After wf-trade-helper shipped (ADR 0009), a PR that only adds a blog article (Hermes, ADR 0004) waited ~8 min for
`Lint, types, tests, build`. Turbo's cache already skipped the unchanged lint, typecheck, test and build tasks. The time
went to Lighthouse: 10 URLs × 3 runs over every app, 6 of them wf-trade-helper's, ~5.5 min, for a change that can't
affect those pages. e2e also ran for every app (it isn't cached).

## Decision

- `scripts/affected.sh` decides what a PR can affect. Turbo's `turbo ls --filter="...[HEAD^1]"` gives the changed
  packages plus their dependents (a change to `packages/ui` affects every app using it). It also treats the root
  `package.json`, the lockfile and `turbo.json` as global.
- Turbo ignores files outside any package (`.github/`, `scripts/`, `lighthouserc.json`, `.prettierrc.json`, …), so a
  change to any of those runs everything. Only `docs/`, `.changeset/`, `skills/`, `.claude/`, root `*.md`, `LICENSE`
  and `skills-lock.json` are treated as harmless.
- In the quality job, lint/typecheck/test/build and e2e get those Turbo filters, and Lighthouse
  (`APPS=… pnpm lighthouse`) audits only the affected apps' URLs. A docs-only PR runs prettier and the toolchain check.
- Pushes to `main` and merge groups still check everything, as a safety net that blocks nothing (Vercel deploys on its
  own).
- The required check keeps its name and always runs (skipping steps, not the job), so the ruleset is unchanged.

## Consequences

- A blog-article PR runs blog-only checks: Lighthouse drops from 30 runs to 6 (~1 min).
- A new app needs its port in `scripts/lighthouse.sh` (`ports`), or the script fails loudly (`docs/new-site.md`).
- If a file outside the packages ever changes what an app builds and isn't in the harmless list, it already forces the
  full run. The risk is a new path added to that list by mistake. Keep the list short.
- A regression that Turbo's graph can't see (a runtime link between two apps, such as the index linking to a site's
  URL) is only caught by the full run on main. Revisit if that ever bites.
