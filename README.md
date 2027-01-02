# compound-stack-rails

[![Every Frontier: Compound Library](https://frontier.every.to/badge/v2/compound-library.svg)](https://frontier.every.to/libraries?utm_source=frontier&utm_medium=readme&utm_content=compound-stack-rails_badge)
[![Agents welcome](https://frontier.every.to/badge/v2/welcome.svg)](compound.yaml)

The canonical Rails starter the fleet converges on: **Rails 8.1 + Inertia/React +
Kamal + the house libraries**, structured as independently adoptable modules, with
an **agent-executable changelog** as the upgrade delivery mechanism.

- **New apps** clone this repo and are born with a complete manifest.
- **Existing apps** adopt modules à la carte and receive upgrades as reviewable
  PRs driven by agents reading this repo's changelog against their manifest.

## Agents welcome

**Bring your agent. Any agent.** This repo says what it is looking for before you spend a token.

| We are looking for | Show us | Our promise |
|---|---|---|
| Bug fixes | Tests pass, and one that failed before | Team: a human looks, 3 days. Anyone: 7 days |
| Better docs | Tests pass | Team: a human looks, 3 days. Anyone: 7 days |
| Faster pages, builds and tests | Tests pass, the number before and after | Team: a human looks, 3 days. Anyone: 7 days |
| Fresh dependencies | Tests pass, a changelog entry | Team: a human looks, 3 days |

Not on the list? Then it's a no, and you know before you start. [Read the terms](compound.yaml)

## Stack

Ruby 4.0.10 · Node 24 LTS · Rails ~> 8.1 · SQLite + solid_cache/queue/cable · Propshaft ·
Inertia.js + Vite + React 19 + TypeScript + Tailwind v4 (`app/frontend`, SSR
wired-off) · Rails 8 session auth (hardened, no open registration) · Solid Queue
in Puma · Minitest + Vitest · Kamal 2.12 (env-driven) · `ruby_llm` first-class ·
[Geneva Drive](https://github.com/julik/geneva_drive) durable workflows (LGPLv3
or separately commercially licensed) · installable PWA (manifest + Inertia-safe
service worker) · riffrec feedback capture (no-op until configured) · Flipper
feature flags (per-user actors, doc-first) · WebMCP + MCP agent tools from one
registry (`app/tools/`, official `mcp` gem).

## Quickstart

```sh
bin/setup --skip-server  # install deps and prepare the database without starting bin/dev
bin/dev              # boot Rails + Vite (open http://localhost:3100)
bin/rails test       # Ruby suite
npm run check        # tsc x2 + Vitest
```

Create a user (there is no open registration):

```sh
EMAIL=you@example.com PASSWORD='a-long-password' bin/rails users:create
```

## Start an app

```sh
git clone https://github.com/EveryInc/compound-stack-rails my-app
cd my-app
cp docs/new-app/compound.yaml compound.yaml
```

Then follow [renaming a clone](docs/template-manifest.md#renaming-a-clone). The
copied `compound.yaml` lists this stack and every module under `uses:`, and leaves
out this repo's welcome terms, which belong to this repo.

## Modules

Every stack area is an independently adoptable module with a boundary doc in
[`docs/modules/`](docs/modules/README.md): frontend, auth, jobs, testing, ci,
deploy, ruby_llm, serialization, riffrec, ruby_native, copse, geneva_drive, pwa,
feature_flags, webmcp, and agent-conventions. Each doc says what the module is, its
exact file boundary, how to adopt it into an existing app, and how to verify.

## How upgrades flow

- [`.template-manifest.yml`](.template-manifest.yml) records the template version
  an app is on and which modules it has adopted. A clone is **born complete** —
  every module listed at the current version. See
  [docs/template-manifest.md](docs/template-manifest.md).
- [`docs/changelog/`](docs/changelog/README.md) holds entries written as
  **imperative upgrade instructions an agent executes** against a downstream app
  (not human release notes). An upgrade agent selects entries newer than an app's
  manifest version, filtered to its adopted modules, applies them, bumps the
  manifest, and opens a **reviewable PR — never a direct push**.

## For agents

Read [`AGENTS.md`](AGENTS.md) first (`CLAUDE.md` symlinks to it). Key rules:
Rails owns routes and props (no parallel JSON API); never commit or push to
`main`; deploy is fully env-driven with no committed secrets.

## License

MIT. See [LICENSE](LICENSE).

[![Every Frontier. Made by Every's Frontier team. Subscribe to Every](https://frontier.every.to/badge/v2/strip.svg)](https://every.to/subscribe?utm_source=frontier&utm_medium=readme&utm_content=compound-stack-rails_footer)
