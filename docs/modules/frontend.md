# Module: frontend

Inertia.js + Vite + React 19 + TypeScript + Tailwind v4, rooted at `app/frontend`,
with SSR wired but off by default.

## What this module is

- `app/frontend` layout with snake_case page identifiers mirroring
  `controller#action` (`render inertia: "home/index"` → `app/frontend/pages/home/index.tsx`).
- A base **`InertiaController`** that every page controller inherits from, carrying
  all `inertia_share` (flash, locale, feedback-capture gate) — so a new page
  cannot ship without shared context.
- Initializer defaults: `version` as a re-evaluated lambda (`ViteRuby.digest`),
  `encrypt_history`, `always_include_errors_hash`,
  `use_script_element_for_initial_page`, `use_data_inertia_head_attribute`.
- A single entrypoint that branches `hydrateRoot`/`createRoot` on
  `data-server-rendered`, so **SSR turns on with no entrypoint change**. SSR is
  disabled by default; `config.ssr_timeout` (2 seconds, `INERTIA_SSR_TIMEOUT` to
  override, blank means the default) bounds the SSR HTTP call, and
  `config/initializers/inertia_ssr_reply.rb` sends an unusable reply down the same
  fallback to client-side rendering as any other SSR failure.
- Enabling SSR is **not env-only**. `npm run build:ssr` writes
  `public/vite-ssr/ssr.js` and `INERTIA_SSR_ENABLED=true` makes Rails call it, but
  the app must also run that bundle with Node (it listens on port 13714). The
  bundle imports its packages from `node_modules` at run time. The production
  image runs neither `build:ssr` nor a server, and ships no Node or
  `node_modules`, so without that deployment work pages stay client-rendered.
- The SSR server listens on `127.0.0.1:13714` only, the address `ssr_url`
  defaults to. To run it in a separate container, change `host` in
  `app/frontend/ssr/ssr.tsx` (and in `ssr.test.ts`) to an address the web
  container can reach, such as `0.0.0.0` on a private network, and set
  `INERTIA_SSR_URL` to that container's URL.
- Page tests sit beside their pages. Both entrypoints leave
  `*.{test,spec}.tsx` out of the page glob so tests never reach a bundle;
  the `pages` shorthand of `@inertiajs/vite` cannot do that.
- Inertia DevTools is off (`config.devtools.enabled = false`): the gem turns it on
  in development, which `bin/tunnel` exposes publicly.
- With `inertia_rails` 3.23 and Inertia.js 3.6+, a tab left open across a deploy
  no longer reloads on a background request (`router.reload`, polling, deferred
  props). That request is dropped, so its props stop updating until the next
  foreground visit. An app that polls should handle the router's `location`
  event when `event.detail.versionChange` is true.
- The layout preloads the code of the page it renders:
  `inertia_page_preload_tag` (in `ApplicationHelper`) looks the page up in Vite's
  manifest and emits a `modulepreload` for its chunk and for the imports the
  entry's tags do not already load. It emits nothing under the Vite dev server or
  for a page without a chunk.
- The template's [package.json](../../package.json) declares the TypeScript version
  range. `npm run check` checks both `tsconfig.app.json` and `tsconfig.node.json`
  before running Vitest.

## Files (the module boundary)

- `app/frontend/**` (entrypoints, pages, lib, styles, ssr, types, test setup)
- `app/controllers/inertia_controller.rb`, `app/controllers/application_controller.rb`
- `app/helpers/application_helper.rb` (`inertia_page_preload_tag`)
- `config/initializers/inertia_rails.rb`, `config/initializers/inertia_ssr_reply.rb`
- `vite.config.ts`, `config/vite.json`, `tsconfig*.json`, `package.json`
- `app/views/layouts/application.html.erb`, `Procfile.dev`, `bin/dev`, `bin/vite`

## Adopt into an existing app

1. Run the `inertia:install` generator (`--framework react --typescript --vite
   --tailwind`), then apply the house conventions above.
2. Match the template's TypeScript range and add the split tsconfig files and
   `npm run check` script. For apps upgrading to TypeScript 7, follow the
   [npm refresh instructions](../changelog/0.7.0-005-npm-refresh.md).
3. Add the SSR keys (with `ssr_timeout`) + `inertia_ssr_reply.rb`, and the
   `data-server-rendered` branch in the entrypoint (SSR stays off).
4. Add `inertia_page_preload_tag` to `ApplicationHelper` and call it in the layout
   right after the Inertia entry tag, with the `page` local's component. Set
   `INERTIA_ENTRY` and `INERTIA_PAGES` there when the app names or places them
   differently. Needs `vite_ruby` 3.10.2 and `inertia_rails` 3.8.0 (3.19.0 for the
   server-rendering test) or newer.

## Verify adoption

- `bin/dev` boots web + Vite; `GET /` renders an Inertia page (200 + component).
- `npm run check` is green; `bin/rails test test/controllers/home_controller_test.rb`
  and `test/initializers/inertia_ssr_test.rb` pass.
- `app/frontend/test/page_bundle.test.ts` and `test/frontend/ssr_build_test.rb`
  pass: no test code in either bundle, and `npm run build:ssr` works.
- `test/helpers/application_helper_test.rb` and
  `test/controllers/inertia_page_preload_test.rb` pass after
  `bin/vite build --mode test`.
