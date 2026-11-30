// SSR entrypoint — built by `npm run build:ssr` into public/vite-ssr/ssr.js,
// which config/initializers/inertia_rails.rb points `ssr_bundle` at.
//
// SSR is OFF by default (INERTIA_SSR_ENABLED unset). This file mirrors the CSR
// entrypoint's page resolution and renders each page to a string on the server.
// Turning SSR on also needs a running Node process: see docs/modules/frontend.md.
import { createInertiaApp } from '@inertiajs/react'
import createServer from '@inertiajs/react/server'
import type { ComponentType } from 'react'
import { renderToString } from 'react-dom/server'

void createServer((page) =>
  createInertiaApp({
    page,
    render: renderToString,
    // Mirror the CSR entrypoint's snake_case "controller/action" resolution.
    resolve: (name) => {
      const pages = import.meta.glob<{ default: ComponentType }>(
        ['../pages/**/*.tsx', '!../pages/**/*.{test,spec}.tsx'],
        { eager: true },
      )
      return pages[`../pages/${name}.tsx`]
    },
    setup: ({ App, props }) => <App {...props} />,
  }),
  { host: '127.0.0.1', port: 13714 },
)
