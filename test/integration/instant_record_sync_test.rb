# frozen_string_literal: true

require "test_helper"

# The doors a phone syncs through (docs/modules/instant_record.md): only for
# someone signed in, only three of them, only their own notes, and only two
# columns in.
class InstantRecordSyncTest < ActionDispatch::IntegrationTest
  setup do
    @mine = notes(:mine)
    @theirs = notes(:theirs)
  end

  test "a visitor finds no sync at all" do
    assert_operator engine_doors.size, :>, 15
    engine_doors.each do |verb, door|
      public_send(verb, door)
      assert_response :not_found, "#{verb} #{door}"
    end
  end

  test "a session that was ended finds none either" do
    sign_in_as users(:one)
    get "/instant_record/bootstrap"
    assert_response :success

    Session.destroy_all
    get "/instant_record/bootstrap"
    assert_response :not_found
  end

  test "a cookie nobody signed is no session" do
    cookies["session_id"] = users(:one).sessions.create!.id.to_s
    get "/instant_record/bootstrap"
    assert_response :not_found
  end

  test "someone signed in finds the three doors and none of the gem's others" do
    sign_in_as users(:one)
    open = engine_doors.select do |verb, door|
      public_send(verb, door)
      response.status != 404
    end
    assert_equal [ [ :get, "/instant_record/bootstrap" ], [ :get, "/instant_record/events" ], [ :post, "/instant_record/mutations" ] ], open.sort
  end

  test "a door is its exact path" do
    sign_in_as users(:one)
    %w[files/Note/bootstrap bootstrap.json BOOTSTRAP sync_notices sync_notices.json shell].each do |door|
      get "/instant_record/#{door}"
      assert_response :not_found, door
    end
  end

  test "the engine is mounted once" do
    mounts = Rails.application.routes.routes.select { |route| route.app.inspect.include?("InstantRecord") || route.path.spec.to_s.start_with?("/instant_record") }
    assert_equal 1, mounts.size
    assert_equal false, Rails.application.config.instant_record.mount_path
  end

  test "the gem asks who is there itself, behind the route" do
    request = ActionDispatch::TestRequest.create
    assert_raises(InstantRecord::Unauthorized) { InstantRecord.config.authenticate_request.call(request) }
    assert_nil InstantRecord.config.scope_from.call(request)
  end

  test "what a client says it is counts for nothing" do
    sign_in_as users(:one)
    get "/instant_record/bootstrap", params: { scope: users(:two).id, sync_partition: "x" },
                                     headers: { "X-Instant-Record-Scope" => users(:two).id.to_s, "X-Instant-Record-Partition" => "user_id:2" }

    assert_response :success
    assert_equal [ @mine.id ], response.parsed_body["records"].map { |row| row["id"] }
  end

  test "only the allowlist syncs" do
    assert_equal [ Note ], InstantRecord.synced_models
    assert_empty InstantRecord::SyncActions.registry

    sign_in_as users(:one)
    write(users(:one), type: "User", changes: { email_address: "other@example.com" })
    assert_equal [ "rejected", "unknown record type" ], @result.values_at("status", "reason")
    assert_equal "one@example.com", users(:one).reload.email_address
  end

  test "a phone is sent its own notes and nobody else's" do
    sign_in_as users(:one)
    get "/instant_record/bootstrap"

    assert_response :success
    assert_equal [ [ "Note", @mine.id ] ], response.parsed_body["records"].map { |row| row.values_at("type", "id") }
    refute_includes response.body, "secret"
  end

  test "nobody hears that somebody else's note was made, changed or destroyed" do
    sign_in_as users(:one)
    @theirs.update!(body: "another secret")
    users(:two).notes.create!(title: "and one more")
    @theirs.destroy!
    @mine.update!(body: "mine again")
    get "/instant_record/events", params: { after: 0 }

    assert_response :success
    assert_includes response.body, "mine again"
    refute_includes response.body, @theirs.id
    refute_includes response.body, "one more"
  end

  test "a note made on a phone belongs to whoever is signed in, whatever it says" do
    sign_in_as users(:one)
    write(Note.new(id: SecureRandom.uuid), operation: "create",
          changes: { title: "From the phone", user_id: users(:two).id.to_s, attributes: { user_id: users(:two).id.to_s }, created_at: "2001-01-01" })

    assert_equal "applied", @result["status"]
    note = Note.find_by!(title: "From the phone")
    assert_equal users(:one), note.user
    assert_operator note.created_at, :>, 1.minute.ago
  end

  test "a change reaches the title and the text and nothing else" do
    sign_in_as users(:one)
    write(@mine, changes: { title: "New", body: "Words", user_id: users(:two).id.to_s, user: "x", nonsense: 1,
                            attributes: { user_id: "9" }, created_at: "2001-01-01", server_version: 99, sync_state: "pending" })

    assert_equal "applied", @result["status"]
    @mine.reload
    assert_equal [ "New", "Words", users(:one).id.to_s, 2, "synced" ], @mine.attributes.values_at("title", "body", "user_id", "server_version", "sync_state")
    assert_operator @mine.created_at, :>, 1.day.ago
  end

  test "somebody else's note can be neither changed, taken over nor removed" do
    sign_in_as users(:one)
    %w[update create destroy].each do |operation|
      write(@theirs, operation:, changes: { title: "Taken" })
      assert_equal "rejected", @result["status"], operation
      refute_includes response.body, "secret"
    end
    assert_equal [ "Theirs", users(:two).id.to_s ], @theirs.reload.values_at(:title, :user_id)
  end

  test "a note without a title is refused and the server's own sent back" do
    sign_in_as users(:one)
    write(@mine, changes: { title: "" })

    assert_equal "rejected", @result["status"]
    assert_equal "Mine", @result["server_attributes"]["title"]
  end

  test "the same write twice is one write" do
    sign_in_as users(:one)
    write(@mine, id: "m-1", changes: { title: "First" })
    @mine.reload.update!(title: "Changed on the web since")
    write(@mine, id: "m-1", changes: { title: "First" })

    assert_equal "Changed on the web since", @mine.reload.title
  end

  test "what waited on a phone for one person is not written as the next" do
    sign_in_as users(:one)
    get "/instant_record/bootstrap"
    key = response.parsed_body["identity"]
    sign_out
    sign_in_as users(:two)
    write(Note.new(id: SecureRandom.uuid), operation: "create", identity: key, changes: { title: "Waited" })

    assert_equal [ "rejected", "identity changed" ], @result.values_at("status", "reason")
    refute Note.exists?(title: "Waited")
  end

  test "nobody hears of an id that was never there" do
    sign_in_as users(:one)
    write(Note.new(id: "ghost"), operation: "destroy")
    assert_equal "applied", @result["status"]

    sign_out
    sign_in_as users(:two)
    get "/instant_record/events", params: { after: 0 }
    refute_includes response.body, "ghost"
  end

  test "what no phone sends is refused, and nothing of it is kept" do
    sign_in_as users(:one)
    good = { id: "m", record_type: "Note", record_id: @mine.id, operation: "update", changes: { title: "Kept" } }
    [ good.except(:id), good.merge(id: "x" * 101), good.merge(record_id: nil), good.merge(record_id: "a b"), good.merge(schema_version: "x"),
      good.merge(base_version: true), good.merge(base_version: [ 1 ]), good.merge(changes: "x"), "x" ].each do |bad|
      post "/instant_record/mutations", as: :json, params: { mutations: [ good, bad ] }
      assert_response :forbidden, bad.inspect
    end
    post "/instant_record/mutations", as: :json, params: { mutations: { a: 1 } }
    assert_response :forbidden
    post "/instant_record/mutations", as: :json, params: { mutations: [ good ] * 501 }
    assert_response :forbidden
    %w[after[]=1 window[]=1 identity[a]=1].each do |query|
      get "/instant_record/events?#{query}"
      assert_response :not_found, query
    end
    assert_equal "Mine", @mine.reload.title
  end

  test "a form on another site cannot write" do
    sign_in_as users(:one)
    post "/instant_record/mutations", params: { mutations: [ { id: "m", record_type: "Note", record_id: @mine.id, operation: "update", changes: { title: "x" } } ] }

    assert_response :unsupported_media_type
    assert_equal "Mine", @mine.reload.title
  end

  test "asking what changed holds no thread" do
    sign_in_as users(:one)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    get "/instant_record/events", params: { after: 0, window: 60 }

    assert_response :success
    response.body
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 5
  end

  test "what a phone writes is kept out of the log" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    assert_equal "[FILTERED]", filter.filter("mutations" => [ { "changes" => { "title" => "private" } } ])["mutations"]
  end

  private

  # Every route of the engine, with something in each segment.
  def engine_doors
    InstantRecord::Engine.routes.routes.map do |route|
      path = route.path.spec.to_s.delete_suffix("(.:format)").gsub(":type", "Note").gsub(":id", @mine.id)
      [ route.verb.downcase.to_sym, "/instant_record#{path}" ]
    end
  end

  def write(record, changes: {}, id: SecureRandom.uuid, type: "Note", operation: "update", identity: nil)
    post "/instant_record/mutations", as: :json, params: { identity:, mutations: [
      { id:, record_type: type, record_id: record.id.to_s, operation:, changes: }
    ] }.compact
    @result = response.parsed_body["results"].first
  end
end

# How the generated app signs in (lib/generators/native_app/templates/Account.swift):
# as a browser does, with the token its pages are given.
class NativeSignInTest < ActionDispatch::IntegrationTest
  AGENT = { "User-Agent" => "Notes/1 CFNetwork/3860.100.1 Darwin/25.0.0", "Accept" => "text/html" }.freeze
  PERSON = { email_address: "one@example.com", password: "Secret-Passw0rd" }.freeze

  setup do
    @forgery_protection = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    SessionsController::RATE_LIMIT_STORE.clear
  end

  teardown { ActionController::Base.allow_forgery_protection = @forgery_protection }

  test "the sign-in page gives the token, and the token signs in" do
    get "/session/new", headers: AGENT
    assert_response :success

    post "/session", params: PERSON.to_json, headers: json("X-XSRF-TOKEN" => cookies["XSRF-TOKEN"])
    assert_response :redirect
    assert cookies["session_id"].present?

    get "/instant_record/bootstrap", headers: AGENT
    assert_response :success
  end

  test "without the token nobody is signed in" do
    get "/session/new", headers: AGENT
    post "/session", params: PERSON.to_json, headers: json

    assert_response :unprocessable_content
    assert cookies["session_id"].blank?
  end

  private

  def json(more = {}) = AGENT.merge("Content-Type" => "application/json", **more)
end
