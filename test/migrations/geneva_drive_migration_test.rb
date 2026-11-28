require "test_helper"
require Rails.root.join("db/migrate/20260818195630_allow_null_hero_on_geneva_drive_workflows")
require Rails.root.join("db/migrate/20261128162305_add_signals_support_to_geneva_drive")

class GenevaDriveMigrationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  class StoredWorkflow < GenevaDrive::Workflow
    step(:first) { Thread.current[:geneva_drive_stored_steps] << [ id, :first ] }
    step(:second) { Thread.current[:geneva_drive_stored_steps] << [ id, :second ] }
    step(:third) { Thread.current[:geneva_drive_stored_steps] << [ id, :third ] }
  end

  class StoredResumableWorkflow < GenevaDrive::Workflow
    resumable_step(:scan) do |iter|
      (iter.cursor...5).each do |position|
        Thread.current[:geneva_drive_stored_steps] << [ id, position ]
        iter.set!(position + 1)
      end
    end
  end

  class MigrationRecord < ActiveRecord::Base
    self.abstract_class = true
  end

  test "nullable hero migration preserves SQLite step history and foreign keys" do
    MigrationRecord.establish_connection(adapter: "sqlite3", database: ":memory:")
    connection = MigrationRecord.connection
    build_pre_migration_schema(connection)
    seed_workflow_history(connection)

    migration = AllowNullHeroOnGenevaDriveWorkflows.new
    migration.define_singleton_method(:connection) { connection }
    migration.migrate(:up)

    assert_equal 1, connection.select_value("SELECT COUNT(*) FROM geneva_drive_workflows")
    assert_equal 1, connection.select_value("SELECT COUNT(*) FROM geneva_drive_step_executions")
    assert_empty connection.select_rows("PRAGMA foreign_key_check")
    assert connection.columns(:geneva_drive_workflows).find { |column| column.name == "hero_type" }.null
    assert connection.columns(:geneva_drive_workflows).find { |column| column.name == "hero_id" }.null
  ensure
    MigrationRecord.connection_pool.disconnect!
  end

  test "workflows stored by 0.6 survive the signals migration and continue" do
    with_0_6_schema do |connection|
      failed = store_0_6_workflow("paused", "failed", failed_at: 1.hour.ago)
      held = store_0_6_workflow("paused", "scheduled")
      queued = store_0_6_workflow("ready", "scheduled")
      crashed = store_0_6_workflow("performing", "in_progress", started_at: 2.hours.ago)
      suspended = store_0_6_workflow("ready", "scheduled", type: StoredResumableWorkflow, step: "scan", cursor: 2)
      stored = stored_rows(connection)

      migrate_signals(:up)

      assert_equal stored, stored_rows(connection)
      assert_empty connection.select_rows("PRAGMA foreign_key_check")

      held_execution = GenevaDrive::Workflow.find(held).current_execution
      clear_enqueued_jobs
      [ failed, held ].each do |id|
        workflow = GenevaDrive::Workflow.find(id)
        workflow.resume!
        assert_enqueued_with job: GenevaDrive::PerformStepJob, args: [ workflow.reload.current_execution.id ]
      end
      assert_equal held_execution, GenevaDrive::Workflow.find(held).current_execution
      assert_equal 1, GenevaDrive::HousekeepingJob.perform_now.fetch(:stuck_in_progress_recovered)

      [ failed, held, queued, crashed, suspended ].each { |id| assert_finishes GenevaDrive::Workflow.find(id) }

      expected = [ failed, held, queued, crashed ].flat_map { |id| [ [ id, :second ], [ id, :third ] ] }
      expected += [ 2, 3, 4 ].map { |position| [ suspended, position ] }
      assert_equal expected, Thread.current[:geneva_drive_stored_steps]
    end
  end

  test "rolling back the signals migration keeps stored rows and leaves the step execution columns" do
    with_0_6_schema do |connection|
      migrate_signals(:up)
      queued = store_0_6_workflow("ready", "scheduled")
      stored = stored_rows(connection)

      migrate_signals(:down)

      assert_not connection.table_exists?(:geneva_drive_signals)
      assert connection.column_exists?(:geneva_drive_step_executions, :signal_id)
      assert connection.column_exists?(:geneva_drive_step_executions, :waiting_since)
      assert_equal stored, stored_rows(connection)

      migrate_signals(:up)

      assert_equal stored, stored_rows(connection)
      assert_finishes GenevaDrive::Workflow.find(queued)
    end
  end

  private

  # SQLite DDL is transactional, so rolling back the savepoint restores the
  # current schema.
  def with_0_6_schema
    Thread.current[:geneva_drive_stored_steps] = []
    ActiveRecord::Base.transaction(requires_new: true) do
      connection = ActiveRecord::Base.connection
      connection.drop_table :geneva_drive_signals
      connection.remove_index :geneva_drive_step_executions, :signal_id
      connection.execute "ALTER TABLE geneva_drive_step_executions DROP COLUMN signal_id"
      connection.execute "ALTER TABLE geneva_drive_step_executions DROP COLUMN waiting_since"
      reset_geneva_drive_schema
      yield connection
      raise ActiveRecord::Rollback
    end
  ensure
    Thread.current[:geneva_drive_stored_steps] = nil
    reset_geneva_drive_schema
  end

  def reset_geneva_drive_schema
    ActiveRecord::Base.connection.schema_cache.clear!
    [ GenevaDrive::Workflow, GenevaDrive::StepExecution, GenevaDrive::Signal ].each(&:reset_column_information)
    GenevaDrive::StepExecution.reset_signal_columns_cache!
    GenevaDrive::Signal.reset_table_available_cache!
  end

  def migrate_signals(direction)
    ActiveRecord::Migration.suppress_messages { AddSignalsSupportToGenevaDrive.new.migrate(direction) }
    reset_geneva_drive_schema
  end

  # Raw rows, so nothing 0.9 defaults leaks into them.
  def store_0_6_workflow(state, execution_state, type: StoredWorkflow, step: "second", cursor: nil, **times)
    now = Time.current
    workflow_id = GenevaDrive::Workflow.insert!(
      { type: type.name, hero_type: "User", hero_id: users(:one).id, state:, next_step_name: step,
        current_step_name: (step if state == "performing"), allow_multiple: true, created_at: now, updated_at: now },
      returning: :id
    ).first.fetch("id")
    GenevaDrive::StepExecution.insert!(
      { workflow_id:, step_name: step, state: execution_state, scheduled_for: 1.minute.ago,
        cursor:, created_at: now, updated_at: now, **times }
    )
    workflow_id
  end

  def stored_rows(connection)
    %w[geneva_drive_workflows geneva_drive_step_executions].map do |table|
      connection.select_all("SELECT * FROM #{table} ORDER BY id").map { |row| row.except("signal_id", "waiting_since") }
    end
  end

  def assert_finishes(workflow)
    5.times do
      execution = workflow.reload.current_execution or break
      GenevaDrive::PerformStepJob.perform_now(execution.id)
    end
    assert_predicate workflow.reload, :finished?
  end

  def build_pre_migration_schema(connection)
    connection.create_table :geneva_drive_workflows do |table|
      table.string :type, null: false
      table.string :hero_type, null: false
      table.integer :hero_id, null: false
      table.string :state, null: false
      table.boolean :allow_multiple, null: false, default: false
      table.timestamps
    end
    connection.add_index :geneva_drive_workflows, [ :hero_type, :hero_id ]
    connection.add_index :geneva_drive_workflows,
      [ :type, :hero_type, :hero_id ],
      unique: true,
      where: "state NOT IN ('finished', 'canceled') AND allow_multiple = 0",
      name: "index_geneva_drive_workflows_unique_ongoing"

    connection.create_table :geneva_drive_step_executions do |table|
      table.integer :workflow_id, null: false
      table.string :step_name, null: false
      table.timestamps
    end
    connection.add_foreign_key :geneva_drive_step_executions,
      :geneva_drive_workflows,
      column: :workflow_id,
      on_delete: :cascade
  end

  def seed_workflow_history(connection)
    connection.execute <<~SQL.squish
      INSERT INTO geneva_drive_workflows
        (id, type, hero_type, hero_id, state, allow_multiple, created_at, updated_at)
      VALUES
        (1, 'TestWorkflow', 'User', 1, 'finished', 0, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
    SQL
    connection.execute <<~SQL.squish
      INSERT INTO geneva_drive_step_executions
        (id, workflow_id, step_name, created_at, updated_at)
      VALUES
        (1, 1, 'complete', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
    SQL
  end
end
