# frozen_string_literal: true

require "test_helper"
require "instant_record/compiler"

# What is compiled for the phone (docs/modules/instant_record.md). A screen that
# reached for another model would put that model's table and code in the app.
class NativeIslandTest < ActiveSupport::TestCase
  test "the phone gets the example, the base classes and nothing else of this app" do
    assert_empty trace.diagnostics
    assert_equal %w[app/models/application_record.rb app/models/note.rb], trace.models
    assert_equal %w[app/screens/note_screen.rb app/screens/notes_screen.rb], trace.screens
    assert_equal %w[app/controllers/application_controller.rb], trace.controllers
    assert_equal %w[20261128090000_create_notes.rb], own_migrations
  end

  test "the phone's table has the columns of this one" do
    phone = ActiveRecord::ConnectionAdapters::SQLite3Adapter.new(adapter: "sqlite3", database: ":memory:")
    plan = InstantRecord::Compiler::BrowserMigrations.plan(root: Rails.root.to_s, migration_paths:, only_files: trace.migrations)
    plan["migrations"].sort_by { |version, _| version.to_i }.each do |_, statements|
      statements.each { |sql| phone.raw_connection.execute_batch(sql) }
    end

    assert_equal columns(Note.connection), columns(phone)
    assert_includes phone.tables, "instant_record_outbox"
  ensure
    phone&.disconnect!
  end

  private

  def migration_paths = Rails.application.config.paths["db/migrate"].existent

  def own_migrations
    trace.migrations.map(&:to_s).grep(/create_notes|create_users|create_sessions|geneva/).map { |path| File.basename(path) }
  end

  def trace
    @trace ||= InstantRecord::Compiler::AppStage.analyze(source: Rails.root.to_s, native: true, migration_paths:).trace
  end

  def columns(connection)
    connection.columns("notes").map { |column| [ column.name, column.sql_type.downcase.sub(/\(6\)/, ""), column.null, column.default ] }.sort
  end
end
