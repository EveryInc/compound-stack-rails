module ApplicationHelper
  # Preloads the code of the Inertia page being rendered. The entry finds that
  # chunk only after it has loaded and run (a dynamic import), which costs a round
  # trip on a blank screen. Files the entry's own tags already load are left out.
  # No component, no chunk for it, or a running Vite dev server: no tags.
  def inertia_page_preload_tag(component, entry: "inertia.tsx", pages: "pages")
    return if component.blank? || ViteRuby.instance.dev_server_running?

    files = vite_entry_files("#{pages}/#{component}.tsx") || vite_entry_files("#{pages}/#{component}.jsx")
    return unless files

    links = (files - Array(vite_entry_files(entry))).map do |file|
      # Same credentials mode as the entry's tags, or the chunk is fetched twice.
      tag.link(rel: "modulepreload", href: path_to_asset(file), crossorigin: "",
               nonce: request&.content_security_policy_nonce)
    end
    safe_join(links, "\n")
  end

  private

  # A Vite entry's script and its static imports, or nil when the manifest lacks it.
  def vite_entry_files(name)
    ViteRuby.instance.manifest.resolve_entries(name).values_at(:scripts, :imports).flatten
  rescue ViteRuby::MissingEntrypointError
    nil
  end
end
