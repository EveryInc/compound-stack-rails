# frozen_string_literal: true

require "test_helper"

class InertiaPagePreloadTest < ActionDispatch::IntegrationTest
  test "the layout preloads the rendered page's own chunk, once, after the entry" do
    get new_session_path

    assert_response :success
    assert_includes preloaded_hrefs, chunk("auth/sign_in")
    assert_not_includes preloaded_hrefs, chunk("home/index")
    assert_equal head_hrefs.uniq, head_hrefs, "no chunk may be loaded or preloaded twice"
    assert_operator response.body.index(ViteRuby.instance.manifest.path_for("inertia.tsx")), :<,
      response.body.index(chunk("auth/sign_in"))
  end

  test "another page preloads its own chunk" do
    get root_path

    assert_includes preloaded_hrefs, chunk("home/index")
    assert_not_includes preloaded_hrefs, chunk("auth/sign_in")
  end

  test "a page the server rendered is preloaded too" do
    with_server_rendering do
      get new_session_path
    end

    assert_select "#app[data-server-rendered=true]"
    assert_includes preloaded_hrefs, chunk("auth/sign_in")
  end

  test "the layout preloads no page chunk around a view that is not an Inertia page" do
    [ {}, { page: "not an Inertia page" } ].each do |locals|
      html = ApplicationController.render(html: "plain", layout: "application", locals: locals)

      assert_includes html, "plain"
      assert_not_includes html, chunk("auth/sign_in")
      assert_not_includes html, chunk("home/index")
    end
  end

  test "a page without a chunk still renders" do
    original = ViteRuby.instance.manifest.method(:resolve_entries)
    ViteRuby.instance.manifest.define_singleton_method(:resolve_entries) do |*names, **options|
      names = names.map { |name| name.to_s.sub("pages/", "no_such_pages/") }
      original.call(*names, **options)
    end

    get new_session_path

    assert_response :success
    assert_not_includes preloaded_hrefs, chunk("auth/sign_in")
  ensure
    ViteRuby.instance.manifest.singleton_class.send(:remove_method, :resolve_entries)
  end

  private

  def chunk(component) = ViteRuby.instance.manifest.path_for("pages/#{component}.tsx")

  def preloaded_hrefs = css_select("link[rel=modulepreload]").map { |link| link["href"] }

  def head_hrefs = css_select("head script[src]").map { |script| script["src"] } + preloaded_hrefs

  # What the renderer does when the SSR server answers, without running one.
  def with_server_rendering
    renderer = InertiaRails::SSRRenderer
    original = renderer.instance_method(:render)
    enabled = InertiaRails.configuration.ssr_enabled
    InertiaRails.configure { |config| config.ssr_enabled = true }
    renderer.define_method(:render) do
      { "head" => [], "body" => '<div id="app" data-server-rendered="true"></div>' }
    end
    yield
  ensure
    renderer.define_method(:render, original)
    InertiaRails.configure { |config| config.ssr_enabled = enabled }
  end
end
