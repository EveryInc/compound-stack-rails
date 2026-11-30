# frozen_string_literal: true

require "test_helper"
require "open3"
require "tmpdir"

class SsrBuildTest < ActiveSupport::TestCase
  test "npm run build:ssr writes the bundle the initializer points at" do
    Dir.mktmpdir do |dir|
      output, status = Open3.capture2e(
        { "VITE_RUBY_SSR_OUTPUT_DIR" => dir }, "npm", "run", "build:ssr", chdir: Rails.root.to_s
      )

      assert status.success?, "npm run build:ssr failed:\n#{output}"
      assert File.exist?(File.join(dir, "ssr.js")), "no ssr.js in the SSR output directory:\n#{output}"
    end

    assert_equal ViteRuby.config.ssr_output_dir.join("ssr.js").to_s,
      InertiaRails.configuration.ssr_bundle
  end
end
