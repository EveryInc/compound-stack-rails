# frozen_string_literal: true

require "test_helper"

# Reads the real test-mode Vite manifest (bin/vite build --mode test), so a chunk
# Vite names or keys differently fails here.
class ApplicationHelperTest < ActionView::TestCase
  # The app's own CSP must not decide these tests.
  setup { request.content_security_policy_nonce_generator = nil }

  test "preloads the page's chunk and the imports the entry does not preload" do
    page = manifest.resolve_entries("#{INERTIA_PAGES}/auth/sign_in.tsx")
    expected = page[:scripts] + (page[:imports] - entry_files)

    assert_equal expected, preloaded_hrefs("auth/sign_in")
    assert_select_preload_attributes "auth/sign_in"
  end

  test "each page gets its own chunk" do
    assert_includes preloaded_hrefs("home/index"), manifest.path_for("#{INERTIA_PAGES}/home/index.tsx")
    assert_not_includes preloaded_hrefs("home/index"), manifest.path_for("#{INERTIA_PAGES}/auth/sign_in.tsx")
  end

  test "leaves out what the entry tags already load and keeps the page's other imports" do
    with_manifest_entries(
      "#{INERTIA_PAGES}/fake/page.tsx" => page_entry(imports: [ { "file" => "/vite-test/shared.js" }, { "file" => entry_files.first } ])
    ) do
      assert_equal [ "/vite-test/page.js", "/vite-test/shared.js" ], preloaded_hrefs("fake/page")
    end
  end

  test "finds a .jsx page" do
    with_manifest_entries("#{INERTIA_PAGES}/fake/page.jsx" => page_entry) do
      assert_equal [ "/vite-test/page.js" ], preloaded_hrefs("fake/page")
    end
  end

  test "emits nothing without a component or for a component the manifest does not know" do
    [ nil, "", "nope/missing", "../entrypoints/inertia" ].each do |component|
      assert_predicate inertia_page_preload_tag(component), :blank?, component.inspect
    end
  end

  # vite_ruby's missing-entry error digests the watched files inside a process-wide
  # Dir.chdir block, which raises when two requests overlap (see
  # test/initializers/inertia_version_thread_safety_test.rb).
  test "a component without a chunk never makes vite_ruby digest the watched files" do
    builder = ViteRuby.instance.builder
    manifest.refresh
    ViteRuby.config.define_singleton_method(:auto_build) { false } # as in production
    builder.define_singleton_method(:last_build_metadata) { |**| raise "digested the watched files" }

    assert_predicate inertia_page_preload_tag("nope/missing"), :blank?
  ensure
    ViteRuby.config.singleton_class.send(:remove_method, :auto_build)
    builder.singleton_class.send(:remove_method, :last_build_metadata)
  end

  test "emits nothing while the Vite dev server runs" do
    ViteRuby.instance.define_singleton_method(:dev_server_running?) { true }

    assert_predicate inertia_page_preload_tag("auth/sign_in"), :blank?
  ensure
    ViteRuby.instance.singleton_class.send(:remove_method, :dev_server_running?)
  end

  test "carries the CSP nonce when the app configures one" do
    request.content_security_policy_nonce_generator = ->(_request) { "n0nce" }

    assert_match 'nonce="n0nce"', inertia_page_preload_tag("auth/sign_in")
  end

  private

  def manifest = ViteRuby.instance.manifest

  def entry_files = manifest.resolve_entries(INERTIA_ENTRY).values_at(:scripts, :imports).flatten

  def preload_links(component)
    Nokogiri::HTML5.fragment(inertia_page_preload_tag(component)).css("link")
  end

  def preloaded_hrefs(component) = preload_links(component).map { |link| link["href"] }

  def assert_select_preload_attributes(component)
    preload_links(component).each do |link|
      assert_equal "modulepreload", link["rel"]
      assert_equal "", link["crossorigin"], "must match the entry's credentials mode or the chunk loads twice"
      assert_nil link["nonce"]
    end
  end

  def page_entry(imports: []) = { "file" => "/vite-test/page.js", "imports" => imports }

  # The real manifest plus extra entries, for shapes this app's two pages lack.
  def with_manifest_entries(extra)
    merged = manifest.refresh.merge(extra)
    manifest.define_singleton_method(:manifest) { merged }
    yield
  ensure
    manifest.singleton_class.send(:remove_method, :manifest)
  end
end
