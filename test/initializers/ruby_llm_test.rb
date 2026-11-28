# frozen_string_literal: true

require "test_helper"
require "ruby_llm/test_helper"

class RubyLlmInitializerTest < ActiveSupport::TestCase
  include RubyLLM::TestHelper

  test "the bundled ruby_llm is on the 2.x line at 2.2.3 or newer" do
    assert_match(/\A2\./, RubyLLM::VERSION)
    assert_operator Gem::Version.new(RubyLLM::VERSION), :>=, Gem::Version.new("2.2.3")
  end

  test "the app boots with the ruby_llm initializer loaded and no API keys set" do
    # If the initializer raised on a missing key/credential, boot would have
    # failed and this suite would not run. Assert it configured successfully.
    assert RubyLLM.config.default_model.present?
  end

  test "RUBY_LLM_MODEL unset resolves default_model to the gemini fallback" do
    assert_nil ENV["RUBY_LLM_MODEL"]
    assert_equal "gemini-2.5-flash", RubyLLM.config.default_model
  end

  test "request_timeout falls back to 60 seconds" do
    assert_equal 60, RubyLLM.config.request_timeout
  end

  # The gem runs its own conversation loop here and emits the event itself;
  # only the provider's HTTP request is replaced (one input and one output token).
  test "a chat logs the token counts of its response" do
    stub_replies "Hello there"

    log = capture_log { RubyLLM.chat.ask("Hi") }

    assert_match(/\[ruby_llm\] chat model=#{default_model} duration=[\d.]+ms tokens=\{"input_tokens":1,"output_tokens":1\}$/, log)
  end

  test "a chat that fails before any usage is reported logs unknown tokens" do
    stub_replies RubyLLM::ServerError.new("down")

    log = capture_log do
      assert_raises(RubyLLM::ServerError) { RubyLLM.chat.ask("Hi") }
    end

    assert_match(/\[ruby_llm\] chat model=#{default_model} .* tokens=unknown$/, log)
  end

  # `:response_tokens` belongs to this completion; `:tokens` can also include
  # earlier attempts at the same reply, such as a fallback's.
  test "the subscriber logs every count reported for the completion" do
    log = capture_log do
      RubyLLM.instrument("chat.ruby_llm", { model: "test-model", tokens: RubyLLM::Tokens.new }) do |event|
        event[:response_tokens] = RubyLLM::Tokens.new(
          input: 14, output: 0, cache_write: 8, cache_write_by_ttl: { "1h" => 8 }
        )
        event[:tokens] = RubyLLM::Tokens.new(input: 99, output: 99)
      end
    end

    counts = JSON.parse(log[/ tokens=(.*)$/, 1])
    assert_equal(
      { "input_tokens" => 14, "output_tokens" => 0, "cache_write_tokens" => 8,
        "cache_write_tokens_by_ttl" => { "1h" => 8 } },
      counts
    )
  end

  test "the subscriber logs unknown tokens when the event carries none" do
    log = capture_log { RubyLLM.instrument("chat.ruby_llm", { model: "test-model" }) { :ok } }

    assert_match(/\[ruby_llm\] chat model=test-model .* tokens=unknown$/, log)
  end

  private

  def default_model = Regexp.escape(RubyLLM.config.default_model)

  def capture_log
    io = StringIO.new
    original = Rails.logger
    Rails.logger = ActiveSupport::Logger.new(io)
    yield
    io.string
  ensure
    Rails.logger = original
  end
end
