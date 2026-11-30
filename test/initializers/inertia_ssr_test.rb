# frozen_string_literal: true

require "test_helper"
require "socket"

module InertiaConfigTestHelper
  INITIALIZER = Rails.root.join("config/initializers/inertia_rails.rb").to_s

  # Runs the initializer with +env+ in place, then puts the configuration back.
  def with_initializer(env = {})
    config = InertiaRails.configuration
    options = config.send(:options).dup
    devtools_enabled = config.devtools.enabled
    original_env = env.keys.index_with { |key| ENV[key] }
    ENV.update(env)
    load INITIALIZER
    yield config
  ensure
    ENV.update(original_env)
    config.send(:options).replace(options)
    config.devtools.enabled = devtools_enabled
  end
end

class InertiaConfigTest < ActiveSupport::TestCase
  include InertiaConfigTestHelper

  test "the SSR timeout is 2 seconds when the env is unset or blank" do
    [ nil, "", "  " ].each do |value|
      with_initializer("INERTIA_SSR_TIMEOUT" => value) do |config|
        assert_equal 2.0, config.ssr_timeout
      end
    end
  end

  test "INERTIA_SSR_TIMEOUT overrides the SSR timeout" do
    with_initializer("INERTIA_SSR_TIMEOUT" => "0.5") do |config|
      assert_equal 0.5, config.ssr_timeout
    end
  end

  # An unset value means "on in development", so it has to be false, not nil.
  test "Inertia DevTools is explicitly off" do
    devtools = InertiaRails.configuration.devtools
    original = devtools.enabled
    devtools.enabled = nil

    with_initializer { assert_equal false, devtools.enabled }
  ensure
    devtools.enabled = original
  end
end

class InertiaSSRDisabledByDefaultTest < ActionDispatch::IntegrationTest
  test "SSR is disabled by default" do
    refute InertiaRails.configuration.ssr_enabled,
      "SSR must ship disabled by default (enable via INERTIA_SSR_ENABLED)"
  end
end

class InertiaSSRFallbackTest < ActionDispatch::IntegrationTest
  include InertiaConfigTestHelper

  test "an SSR server that never answers is bounded by the timeout" do
    with_ssr(env: { "INERTIA_SSR_TIMEOUT" => "0.5" }) do
      calls = []
      # Times the SSR call alone: the first page render may build the assets.
      ActiveSupport::Notifications.subscribed(->(event) { calls << event }, "ssr.inertia_rails") { get root_path }

      assert_client_side_render
      assert_equal 1, calls.size
      assert_includes 500..1900, calls.first.duration
    end
  end

  test "an HTML reply falls back to client-side rendering" do
    assert_falls_back http("200 OK", "<html>reply-text</html>", type: "text/html")
  end

  test "an empty reply falls back to client-side rendering" do
    assert_falls_back http("200 OK", "")
  end

  test "a 204 reply falls back to client-side rendering" do
    assert_falls_back "HTTP/1.1 204 No Content\r\nConnection: close\r\n\r\n"
  end

  [
    [], [ "reply-text" ], {}, "reply-text", 5, true, nil, { head: [] }, { body: "reply-text" },
    { head: "reply-text", body: "" }, { head: [ 1 ], body: "reply-text" }, { head: [], body: [ "reply-text" ] }
  ].each do |reply|
    test "a 200 reply of #{reply.to_json} falls back to client-side rendering" do
      assert_falls_back http("200 OK", reply.to_json)
    end
  end

  test "a 304 reply without a body falls back to client-side rendering" do
    assert_falls_back "HTTP/1.1 304 Not Modified\r\nConnection: close\r\n\r\n"
  end

  [ [ "reply-text" ], [], "reply-text", 5, true, nil ].each do |reply|
    test "a 500 reply of #{reply.to_json} falls back to client-side rendering" do
      assert_falls_back http("500 Internal Server Error", reply.to_json)
    end
  end

  test "an HTML error reply falls back to client-side rendering" do
    assert_falls_back http("502 Bad Gateway", "<html>reply-text</html>", type: "text/html")
  end

  test "a rendered page is served" do
    reply = { head: [ "<title>From SSR</title>" ], body: "<div id=\"app\">ssr-body</div>" }.to_json
    with_ssr(reply: http("200 OK", reply)) do |errors|
      get root_path

      assert_response :success
      assert_includes response.body, "ssr-body"
      assert_empty errors
    end
  end

  test "the SSR server's own error keeps its message" do
    reply = { error: "window is not defined", type: "browser-api" }.to_json
    with_ssr(reply: http("500 Internal Server Error", reply)) do |errors|
      get root_path

      assert_client_side_render
      assert_equal [ "window is not defined" ], errors.map(&:message)
    end
  end

  test "an error raised by the page's own code is not swallowed" do
    assert_surfaces { |raiser| InertiaRails.configuration.prop_transformer = ->(props:) { raiser.call } }
  end

  test "an error raised inside the SSR call is not swallowed" do
    assert_surfaces { |raiser| InertiaRails.configuration.ssr_url = -> { raiser.call } }
  end

  test "an error raised by on_ssr_error is not swallowed" do
    assert_surfaces { |raiser| InertiaRails.configuration.on_ssr_error = ->(*) { raiser.call } }
  end

  private

  # Yields a callable that raises, for the block to put where it should surface from.
  def assert_surfaces
    [ JSON::ParserError, TypeError ].each do |error_class|
      with_ssr(reply: http("200 OK", "")) do |errors|
        yield -> { raise error_class, "from the app" }

        raised = assert_raises(error_class) { get root_path }
        assert_equal "from the app", raised.message
        assert_empty errors
      end
    end
  end

  def assert_falls_back(reply)
    with_ssr(reply: reply) do |errors, log|
      get root_path

      assert_client_side_render
      assert_equal 1, errors.size
      assert_kind_of InertiaRails::SSRError, errors.first
      assert_includes log.string, "falling back to CSR"
      refute_includes log.string, "reply-text"
      assert_nil errors.first.cause
    end
  end

  def assert_client_side_render
    assert_response :success
    assert_inertia_component "home/index"
    refute_includes response.body, "data-server-rendered"
  end

  # Enables SSR against a real TCP server that sends +reply+, or nothing at all
  # when it is nil. Yields the errors on_ssr_error received and the log.
  def with_ssr(env: {}, reply: nil)
    server = TCPServer.new("127.0.0.1", 0)
    thread = Thread.new { serve(server, reply) }
    errors = []
    log = StringIO.new
    logger = ActiveSupport::Logger.new(log)

    with_initializer(env) do |config|
      config.ssr_enabled = true
      config.ssr_bundle = nil
      config.ssr_url = "http://127.0.0.1:#{server.addr[1]}"
      log_error = config.on_ssr_error
      config.on_ssr_error = lambda do |error, page|
        errors << error
        log_error.call(error, page)
      end

      Rails.logger.broadcast_to(logger)
      yield errors, log
    ensure
      Rails.logger.stop_broadcasting_to(logger)
    end
  ensure
    thread&.kill&.join
    server&.close
  end

  def serve(server, reply)
    open_sockets = []
    loop do
      socket = server.accept
      open_sockets << socket
      next unless reply

      length = 0
      while (line = socket.gets) && line != "\r\n"
        length = line.split(":", 2).last.to_i if line.downcase.start_with?("content-length:")
      end
      socket.read(length)
      socket.write(reply)
      socket.close
    end
  ensure
    open_sockets.each { |socket| socket.close unless socket.closed? }
  end

  def http(status, body, type: "application/json")
    "HTTP/1.1 #{status}\r\nContent-Type: #{type}\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}"
  end
end
