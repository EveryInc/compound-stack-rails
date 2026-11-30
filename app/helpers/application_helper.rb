module ApplicationHelper
  INERTIA_ENTRY = "inertia.tsx" # as in the layout's entry tag
  INERTIA_PAGES = "pages" # relative to Vite's sourceCodeDir

  # Preloads the code of the Inertia page being rendered. The entry finds that
  # chunk only after it has loaded and run (a dynamic import), which costs a round
  # trip on a blank screen. Files the entry's own tags already load are left out.
  # No component, no chunk for it, or a running Vite dev server: no tags.
  def inertia_page_preload_tag(component)
    return if component.blank? || ViteRuby.instance.dev_server_running?

    files = vite_entry_files("#{INERTIA_PAGES}/#{component}.tsx") || vite_entry_files("#{INERTIA_PAGES}/#{component}.jsx")
    return unless files

    links = (files - Array(vite_entry_files(INERTIA_ENTRY))).map do |file|
      # Same credentials mode as the entry's tags, or the chunk is fetched twice.
      tag.link(rel: "modulepreload", href: path_to_asset(file), crossorigin: "",
               nonce: request&.content_security_policy_nonce)
    end
    safe_join(links, "\n")
  end

  private

  # nil when the manifest lacks the entry. Not `resolve_entries`: its missing-entry
  # error digests the watched files inside a process-wide Dir.chdir block, which
  # raises when two requests overlap. vite_ruby has no public lookup that returns nil.
  def vite_entry_files(name)
    manifest = ViteRuby.instance.manifest
    entry = manifest.send(:lookup, name)
    [ entry, *manifest.import_chunks_for(entry) ].pluck("file") if entry
  end
end
