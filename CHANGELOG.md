# Changelog

Human-readable index of the agent-executable entries under
[`docs/changelog/`](docs/changelog/README.md). Each entry is written as upgrade
instructions an agent applies to a downstream app — see the README there for the
filter+apply algorithm.

## 0.13.2

- **0.13.2-001** · _fix_ · frontend, jobs, testing, deploy — [Update four Ruby dependencies](docs/changelog/0.13.2-001-ruby-dependencies.md).
  Puma 8.1.3 hardens TLS and request logging. image_processing 2.2.2 restricts
  operation dispatch and supports processor mixins. The bundle also picks up
  Inertia Rails 3.24.0 and Selenium WebDriver 4.54.0.
- **0.13.2-002** · _fix_ · frontend, auth, jobs, testing, deploy, webmcp, ci — [Patch Action Cable's WebSocket driver](docs/changelog/0.13.2-002-websocket-driver.md).
  websocket-driver 0.9.1 fixes CVE-2026-140015, a memory exhaustion issue after
  a connection closes.

## 0.13.1

- **0.13.1-001** · _fix_ · frontend — [Bind the SSR server to loopback](docs/changelog/0.13.1-001-ssr-loopback.md).
  The SSR server took the library's default host, every interface. It now
  listens on `127.0.0.1:13714`, and `ssr_url` defaults to the same address.

## 0.13.0

- **0.13.0-001** · _feat_ · frontend — [Preload the Inertia page's chunk](docs/changelog/0.13.0-001-preload-inertia-page-chunk.md).
  The layout emits a `modulepreload` for the chunk of the page being rendered, so
  the browser no longer waits for the entry to run before it asks for the page.

## 0.12.0

- **0.12.0-001** · _fix_ · auth — [Sign-out history, return address, and session rows](docs/changelog/0.12.0-001-sign-out-history-return-url-session-rows.md).
  Sign-out clears Inertia's encrypted page history, only a GET request is kept
  as the address to return to after sign-in, and signing in again replaces the
  browser's previous session row.

## 0.11.3

- **0.11.3-001** · _fix_ · webmcp — [Reload the page after a tool writes](docs/changelog/0.11.3-001-webmcp-reload-after-write.md).
  After a browser agent's tool call changed data, the open page kept showing
  the old props. A successful call to a tool not marked read-only now reloads
  them in the background, without cancelling the user's own visits or submits.

## 0.11.2

- **0.11.2-001** · _feat_ · geneva_drive — [Geneva Drive 0.9.0](docs/changelog/0.11.2-001-geneva-drive-0-9.md).
  Adds signals, `removed_step` and `resume_at!`, via one generated migration.
  Workflows stored by 0.6.0 continue; a permanent test carries 0.6 rows through
  the migration and on to completion.

## 0.11.1

- **0.11.1-001** · _fix_ · ruby_llm — [ruby_llm 2.2 and real token counts](docs/changelog/0.11.1-001-ruby-llm-2-2.md).
  `~> 2.2.3`. The `chat.ruby_llm` subscriber logged a `RubyLLM::Tokens`
  object; it now logs the counts of the completion, or `unknown`. Only for
  an app with no RubyLLM tables; an app that stores chats skips it and a person
  takes that upgrade.

## 0.11.0

- **0.11.0-001** · _fix_ · frontend — [inertia_rails 3.23 with a bounded SSR call](docs/changelog/0.11.0-001-inertia-rails-3-23.md).
  The gem now sets its own 10-second SSR timeout, which silently disables the
  2-second patch, so the bound moves to `config.ssr_timeout`. Unusable SSR
  replies fall back to client-side rendering instead of a 500, and Inertia
  DevTools is off.

## 0.10.2

- **0.10.2-001** · _fix_ · webmcp — [Report unexpected tool exceptions](docs/changelog/0.10.2-001-report-tool-exceptions.md).
  An exception inside a tool, other than `ApplicationTool::Error`, vanished
  behind "Internal error". It is now reported once through `Rails.error` with
  the tool name, and without the tool's arguments, as context.

## 0.10.1

- **0.10.1-001** · _fix_ · frontend — [Keep page tests out of the bundles and repair the SSR build](docs/changelog/0.10.1-001-page-bundle-and-ssr-build.md).
  Page tests and the testing library shipped in the client build and crashed the
  SSR bundle at boot, and `npm run build:ssr` failed on a doubled entry path.
  Both page globs now leave tests out, the script uses the Vite plugin's SSR
  settings, and the comment and docs no longer call enabling SSR env-only.
- **0.10.1-002** · _fix_ · frontend — [Set the document language](docs/changelog/0.10.1-002-document-language.md).
  The application layout's `<html>` now carries `lang` from `I18n.locale`.

## 0.10.0

Dependency refresh that clears the open gem and npm advisories.

- **0.10.0-001** · _fix_ · frontend, auth, jobs, testing, deploy, webmcp — [Gem refresh](docs/changelog/0.10.0-001-gem-refresh.md).
  Rails 8.1.4.1, puma 8.1.2, rack 3.2.9, sqlite3 2.10.2, mcp 1.11.0 and the rest
  of the bundle inside their current majors; `bin/bundler-audit` is clean again.
- **0.10.0-002** · _fix_ · frontend, testing — [npm refresh](docs/changelog/0.10.0-002-npm-refresh.md).
  React 19.3.1, Inertia 3.11, Vite 8.3.8, Vitest 5.1 and undici 8.13; `npm audit`
  is clean again.
- **0.10.0-003** · _fix_ · deploy, ci — [Ruby 4.0.10](docs/changelog/0.10.0-003-ruby-4-0-10.md).
  Fixes CVE-2026-132825. Moves ruby/setup-ruby to v1.343.0 in the same step,
  because v1.326.0 cannot install it, and actions/setup-node to v7.1.0.

## 0.8.1

- **0.8.1-001** · _fix_ · deploy — [Drop the SQLite file precompile leaves in the image](docs/changelog/0.8.1-001-drop-precompile-sqlite.md).
  `assets:precompile` left an empty `storage/production.sqlite3` in the image,
  which Docker copies into a brand-new storage volume, so a first deploy skipped
  the queue, cache, and cable schemas and Solid Queue crashed on boot.

## 0.8.0

- **0.8.0-001** · _feat_ · webmcp — [Add WebMCP module](docs/changelog/0.8.0-001-add-webmcp-module.md).
  One agent-tool registry (`app/tools/`, official `mcp` gem) serves an MCP
  server and WebMCP browser tools. Signed-in pages register tools on the
  browser's model context and unregister them on sign-out. Calls go through a
  session + CSRF JSON endpoint. Includes a `bin/rails g tool` generator and a
  stubbed-`modelContext` test harness.

## 0.7.0

Dependency refresh so new clones and upgraded apps stop installing stale
versions.

- **0.7.0-001** · _refactor_ · deploy, ci — [Ruby 4.0.7 and Node 24](docs/changelog/0.7.0-001-ruby-4-and-node-24.md).
  `.ruby-version`, the Dockerfile base image and the Dockerfile Node build move
  to Ruby 4.0.7 and Node 24.21.0 (Active LTS); Bundler 4.0.21.
- **0.7.0-002** · _feat_ · ruby_llm — [ruby_llm 2.0](docs/changelog/0.7.0-002-ruby-llm-2.md).
  `~> 2.0`, drops the removed `model_registry_class` / `use_new_acts_as`
  settings, and removes the CVE-2026-67991 bundler-audit ignore that 2.0.0 fixes.
- **0.7.0-003** · _feat_ · geneva_drive — [Geneva Drive 0.6.0](docs/changelog/0.7.0-003-geneva-drive-0-6.md).
  Resumable steps, per-step job options, and the in-progress recovery index,
  via three generated migrations.
- **0.7.0-004** · _refactor_ · frontend, auth, jobs, testing, deploy, copse — [Gem refresh](docs/changelog/0.7.0-004-gem-refresh.md).
  Rails 8.1.4, image_processing 2.1 with explicit `ruby-vips`, and every other
  gem at its latest compatible release.
- **0.7.0-005** · _refactor_ · frontend — [npm refresh](docs/changelog/0.7.0-005-npm-refresh.md).
  React 19.3, Inertia 3.7, Vite 8.3, TypeScript 7, Vitest 5 (clears an
  `@vitest/mocker` advisory).
- **0.7.0-006** · _refactor_ · ci — [Actions and npm Dependabot](docs/changelog/0.7.0-006-ci-actions-and-npm-dependabot.md).
  checkout v7.0.1, cache v6.1.0, setup-node v7.0.0, setup-ruby v1.326.0, and
  Dependabot now watches npm.

## 0.6.0

- **0.6.0-001** · _feat_ · feature_flags — [Add feature flags module](docs/changelog/0.6.0-001-add-feature-flags-module.md).
  Registers Flipper as the house feature-flag choice, documentation-first:
  per-user actors, a YAML registry that production creates disabled, an
  admin-only dashboard, a client reader, the rollout ladder, the cleanup
  migration, and test conventions, all as Cora runs them.

## 0.5.1

- **0.5.1-001** · _fix_ · frontend — [Inertia asset-version chdir race](docs/changelog/0.5.1-001-inertia-version-chdir-race.md).
  `ViteRuby.digest` runs inside a process-wide `Dir.chdir` block, so concurrent
  Inertia requests raised "conflicting chdir during another chdir block" and 500'd.
  Mutex-guarded, and memoized outside development/test.

## 0.5.0

- **0.5.0-001** · _feat_ · pwa — [Add PWA module](docs/changelog/0.5.0-001-add-pwa-module.md).
  Installable out of the box via Rails' built-in PwaController: config-driven
  manifest and layout identity, Inertia-safe service worker (navigate-only,
  rejection-only offline fallback), static offline page, client registration.

## 0.4.0

- **0.4.0-001** · _feat_ · geneva_drive — [Add Geneva Drive workflow module](docs/changelog/0.4.0-001-add-geneva-drive-module.md).
  Released 0.5.0 engine, generated persistence, Solid Queue housekeeping,
  SQLite history-preservation guard, runtime compatibility proof, and an
  independently adoptable module boundary.

## 0.3.0

- **0.3.0-001** · _feat_ · copse — [Add copse dev-environment module](docs/changelog/0.3.0-001-add-copse-module.md).
  Deterministic per-app/per-worktree dev hostnames, ports, and databases; copse
  launcher as bin/dev with web first in Procfile.dev.

## 0.2.3

- **0.2.3-001** · _fix_ · deploy, frontend — [Deploy hardening from the first tenant](docs/changelog/0.2.3-001-deploy-hardening-from-first-tenant.md).
  Dockerfile ships .ruby-version + Node for the Vite build; optional remote
  builder; KAMAL_IMAGE and fresh-clone credentials documented.

## 0.2.2

- **0.2.2-001** · _feat_ · frontend — [Cloudflare tunnel previews](docs/changelog/0.2.2-001-cloudflared-tunnel-previews.md).
  Adds `bin/tunnel` (cloudflared quick tunnel over Rails-served built assets) and
  allows `*.trycloudflare.com` in development host authorization.

## 0.2.1

- **0.2.1-001** · _fix_ · auth, deploy — [Enforce production SSL](docs/changelog/0.2.1-001-enforce-production-ssl.md).
  Re-enables assume_ssl/force_ssl so session cookies ship Secure with HSTS.
- **0.2.1-002** · _fix_ · riffrec — [Rename capture key to RIFFREC_PUBLIC_KEY](docs/changelog/0.2.1-002-riffrec-public-key-rename.md).
  Browser-shipped key moves from env.secret to env.clear; no secret-shaped naming.
- **0.2.1-003** · _fix_ · auth, agent-conventions — [Sign-in submit test + AGENTS.md module list](docs/changelog/0.2.1-003-signin-submit-test-and-agents-module-list.md).

## 0.2.0

- **0.2.0-001** · _feat_ · ruby_native — [Add Ruby Native module](docs/changelog/0.2.0-001-add-ruby-native-module.md).
  Registers rubynative.com as a house module for native iOS/Android distribution;
  documentation-first, no gem or license in the template.

## 0.1.0

- **0.1.0-001** · _feat_ · all modules — [Initial template](docs/changelog/0.1.0-001-initial-template.md).
  Establishes the born-complete baseline: Rails 8.1 + Inertia/React + Kamal + the
  house modules (frontend, auth, jobs, testing, ci, deploy, ruby_llm,
  serialization, riffrec, agent-conventions).
