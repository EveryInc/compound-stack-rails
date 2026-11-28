# frozen_string_literal: true

# InstantRecord (docs/modules/instant_record.md): who may sync, through which
# doors, and which models.
module SyncSession
  # What a phone asks of the engine, by path under the mount. The gem has more
  # controllers; not all of them ask who is there (sync notices), and some are for
  # things this module does not use (files, shells, pages of history, development
  # screens). A door that is not listed here does not exist. To use `sync_file` or
  # `sync_window`, open its doors here, on purpose.
  DOORS = {
    "/bootstrap" => "GET",
    "/events" => "GET",
    "/mutations" => "POST"
  }.freeze

  # More than any phone sends: the gem's client sends 100 changes at a time.
  MOST_BYTES = 5.megabytes
  MOST_MUTATIONS = 500
  ID = /\A[A-Za-z0-9_.:\-]{1,100}\z/
  VERSION = /\A\d{0,18}\z/

  # The scope of a change that is nobody's. An id that is never a person's.
  NOBODY = "nobody"

  module_function

  # The session behind a request: the same signed cookie as the pages
  # (Authentication#find_session_by_cookie). Asked more than once in a request.
  def find(request)
    request.env.fetch("sync_session") do |key|
      id = request.cookie_jar.signed[:session_id]
      request.env[key] = id && Session.find_by(id: id)
    end
  end

  # The route constraint. By the time it runs the mount has moved its own path
  # into SCRIPT_NAME, so `path_info` is the door.
  def matches?(request)
    DOORS[request.path_info] == request.request_method && plain_query?(request) && find(request).present?
  end

  # The gem reads a query before it asks who is there.
  def plain_query?(request) = request.query_parameters.values.none? { |value| value.respond_to?(:each) }

  # Nothing a phone sends is refused here. The gem answers some of the rest with an
  # exception, and keeps some of it forever.
  def well_formed?(request)
    return true if request.get?

    mutations = request.request_parameters["mutations"]
    request.content_length.to_i <= MOST_BYTES && mutations.is_a?(Array) && mutations.size <= MOST_MUTATIONS &&
      mutations.all? { |mutation| mutation?(mutation) }
  end

  def mutation?(mutation)
    mutation.is_a?(Hash) && [ mutation["id"], mutation["record_id"] ].all? { |id| id.is_a?(String) && id.match?(ID) } &&
      %w[schema_version base_version].all? { |name| mutation[name].nil? || (!mutation[name].respond_to?(:each) && mutation[name].to_s.match?(VERSION)) } &&
      (mutation["changes"].nil? || mutation["changes"].is_a?(Hash))
  end
end

InstantRecord.configure do |config|
  # Whose rows: compared with a model's `sync_scope` column, which is a string.
  # The gem's default believes a header the client sends. This one does not.
  config.scope_from = ->(request) { SyncSession.find(request)&.user_id&.to_s }
  config.partition_from = ->(_request) { nil }

  # Asked again behind the route, so that a mount without its constraint is
  # still closed.
  config.authenticate_request = lambda do |request|
    raise InstantRecord::Unauthorized unless SyncSession.find(request)
    raise InstantRecord::Forbidden unless SyncSession.well_formed?(request)
  end
end

Rails.application.config.to_prepare do
  # The allowlist. Never leave it empty: to the gem, an empty list means every
  # model that includes InstantRecord::Syncable.
  InstantRecord.sync(Note)

  # A change with no scope is sent to everyone. The gem logs one when somebody
  # destroys an id it does not know. Here every row has an owner, so such a change
  # is nobody's. An app with rows for everyone takes this out, on purpose.
  InstantRecord::Change.class_eval do
    before_create :belong_to_someone

    def belong_to_someone
      self.scope ||= SyncSession::NOBODY
    end
  end
end
