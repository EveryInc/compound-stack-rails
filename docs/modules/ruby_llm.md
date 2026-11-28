# Module: ruby_llm

`ruby_llm` (~> 2.2.3) is a first-class default: a unified API over OpenAI,
Anthropic, and Gemini. It boots test-safe with no keys — each provider is simply
unavailable until a key is set.

## What this module is

- `config/initializers/ruby_llm.rb` reads keys from `ENV` first, then encrypted
  credentials (guarded so a missing master key never raises the boot).
- `default_model` defaults to `gemini-2.5-flash` (`RUBY_LLM_MODEL` to override);
  `request_timeout` defaults to 60s (`RUBY_LLM_REQUEST_TIMEOUT`).
- No `model_registry_class` or `use_new_acts_as`: 2.0 removed both settings
  (setting them only logs a warning). In Rails the model registry reads a
  `ruby_llm_models` table when one exists and otherwise falls back to the bundled
  JSON catalog; the template ships no such table. Opt a model into persisted
  chats with `acts_as_chat` / `acts_as_message` (see the persistence opt-in below).
- 2.x emits instrumentation only through `config.instrumenter`; its Railtie sets
  that to `ActiveSupport::Notifications`, so the subscriber below works unchanged.
- A `chat.ruby_llm` `ActiveSupport::Notifications` subscriber logs one structured
  line per completion (model, duration, tokens) into the normal Rails log. Tokens
  are `RubyLLM::Tokens#to_h` as JSON, for example
  `tokens={"input_tokens":14,"output_tokens":5}`: a count the provider did not
  report is absent, a reported zero stays. With no counts the line says
  `tokens=unknown`. It reads `:response_tokens`, this completion alone; `:tokens`
  can also include earlier attempts at the same reply, and `:total_tokens` does
  not exist.

## Files (the module boundary)

- `Gemfile` — `gem "ruby_llm", "~> 2.2.3"`
- `config/initializers/ruby_llm.rb`
- `.env.example` — the `OPENAI_API_KEY` / `ANTHROPIC_API_KEY` / `GEMINI_API_KEY` /
  `RUBY_LLM_MODEL` / `RUBY_LLM_REQUEST_TIMEOUT` placeholder names.
- `test/initializers/ruby_llm_test.rb`

## Adopt into an existing app

1. `bundle add ruby_llm --version "~> 2.2.3"`.
2. Copy `config/initializers/ruby_llm.rb` and the `.env.example` LLM entries.
3. Set at least one provider key in `ENV` or credentials to make a provider live.

## Verify adoption

- `bin/rails test test/initializers/ruby_llm_test.rb` (boots with no keys; the
  default model and timeout fall back correctly; the notification subscriber logs).

## Opt-ins & non-adoptions

- **Persisted chats are opt-in.** The template ships no `ruby_llm_*` tables and no
  `Chat`, `Message` or agent. Without those tables one-shot usage is simply not
  stored. To opt in, do not run `bin/rails g ruby_llm:install` blind: it offers to
  replace `config/initializers/ruby_llm.rb` (decline), and it writes models,
  migrations and an `ApplicationAgent`, and installs Active Storage.
- **`ruby_llm:upgrade` is for apps that already store chats.** In an app without
  those tables its migration fails, and it creates an `ApplicationAgent` that
  names a `Chat` class the app does not have. See
  `docs/changelog/0.11.1-001-ruby-llm-2-2.md`.
- **`ruby_llm:tool` writes into `app/tools`**, which this template uses for the
  WebMCP registry. Both can live there, but a `RubyLLM::Tool` is not an
  `ApplicationTool` and does not belong in `ToolRegistry::TOOLS`.
- **Extra providers** ship as separate gems on the 2.x provider API, for example
  `ruby_llm-typesafe` (needs `ruby_llm >= 2.0`). Add the gem plus a small
  initializer that sets its key from `ENV`. 2.2 renamed provider methods
  (`format_*` to `render_*`, `extract_*` to `parse_*`), so use a release of the
  provider gem that supports 2.2.

- **`leva`** (LLM eval harness) is an optional add-on. Add the gem and
  `mount Leva::Engine => "/leva"` in `config/routes.rb` when you need eval runs.
- **`rails_js_logger` is intentionally NOT used** — it does not exist as a
  maintained gem; frontend logging goes through the browser console / Vite.
