# frozen_string_literal: true

InertiaRails.configure do |config|
  # Lambda so the asset version is re-read on each request rather than frozen at
  # boot — a rebuilt frontend invalidates client history without a server restart.
  #
  # The lock is load-bearing. ViteRuby.digest computes inside
  # ViteRuby::Config#within_root, which is `Dir.chdir(root) { ... }` — and
  # block-form Dir.chdir is PROCESS-WIDE. A second thread entering while the first
  # is inside raises "conflicting chdir during another chdir block", so under Puma
  # two concurrent Inertia requests 500. vite_ruby's own 1-second memo narrows that
  # window without closing it, and is itself read and written unsynchronized.
  #
  # development/test recompute on every call, so a rebuilt frontend still
  # invalidates client history. Everywhere else the watched files cannot change for
  # the life of the process (a rebuild ships a new container), so the first digest
  # is memoized and no later request pays for the glob + SHA1 again.
  vite_digest_lock = Mutex.new
  vite_digest = nil

  config.version = lambda do
    vite_digest_lock.synchronize do
      next ViteRuby.digest if Rails.env.local?

      vite_digest ||= ViteRuby.digest
    end
  end
  config.encrypt_history = true
  config.always_include_errors_hash = true
  config.use_script_element_for_initial_page = true
  config.use_data_inertia_head_attribute = true

  # On by default in development, where it records every request and serves the
  # recordings to anyone who can reach the app. bin/tunnel makes that the public.
  config.devtools.enabled = false

  # --- SSR: wired but disabled by default (KTD5) ---
  # The app side is in place — the entrypoint branches CSR/SSR on
  # data-server-rendered, the render call is bounded by
  # config.ssr_timeout below, and the layout emits
  # inertia_ssr_head. The deployment side is not: `npm run build:ssr` writes the
  # bundle, but the production image has no Node or node_modules and nothing
  # starts the SSR server. Setting INERTIA_SSR_ENABLED=true alone keeps every
  # page client-rendered. See docs/modules/frontend.md.
  config.ssr_enabled = ActiveModel::Type::Boolean.new.cast(ENV.fetch("INERTIA_SSR_ENABLED", false))
  config.ssr_url = ENV.fetch("INERTIA_SSR_URL", "http://127.0.0.1:13714")
  config.ssr_bundle = Rails.root.join("public/vite-ssr/ssr.js").to_s

  # Seconds for each of connecting, writing and reading, so a hung SSR process
  # cannot hold a Puma thread. The gem's own default is 10. Always set it here:
  # the gem also reads INERTIA_SSR_TIMEOUT, and a blank value there would fail
  # every SSR call.
  config.ssr_timeout = Float(ENV["INERTIA_SSR_TIMEOUT"].presence || 2)

  # On any SSR failure, log the failing component and fall back to CSR rather
  # than surfacing an error to the user (ssr_raise_on_error stays false).
  config.on_ssr_error = lambda do |error, page|
    Rails.logger.error(
      "[inertia-rails] SSR render failed for #{page&.dig(:component) || 'unknown component'}, " \
      "falling back to CSR: #{error.message}"
    )
  end
end
