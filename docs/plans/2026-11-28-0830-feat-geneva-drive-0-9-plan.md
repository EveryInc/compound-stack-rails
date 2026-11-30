---
title: Geneva Drive 0.9 - Plan
type: feat
date: 2026-11-28
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-plan-bootstrap
execution: code
---

# Geneva Drive 0.9 - Plan

## Goal Capsule

- **Objective:** apps on this template can take Geneva Drive 0.9.0 without losing or stranding workflows stored by 0.6.0.
- **Means:** bump the gem, generate its one new migration, and keep a test that carries 0.6-schema rows through it.
- **Authority:** the request, then AGENTS.md, then the gem's source.
- **Stop when:** a 0.6 workflow fails to load or continue, or the migration changes existing rows.

## Product Contract

### Problem Frame

Dependabot can only change the lockfile, so its pull request leaves out the migration, schema, docs and changelog entry that a Geneva Drive release needs.

### Requirements

- R1. `geneva_drive` is the only gem whose version or constraint changes.
- R2. Paused and in-flight workflows stored on the 0.6 schema keep every row and finish under 0.9.0.
- R3. Rollback and lock behavior is tested or measured, and documented for apps with data.
- R4. Template version 0.11.2 carries an agent-executable entry with a Verify section.

### Scope Boundaries

- No workflow uses signals, `removed_step` or the Sidekiq dispatcher in this change.

## Planning Contract

### Key Technical Decisions

- KTD1. **Keep the generated migration as emitted, apart from array spacing.** The 0.9.0 installer adds one migration, `AddSignalsSupportToGenevaDrive`: a new table plus two nullable columns and an index on step executions. It rebuilds no populated table on SQLite.
- KTD2. **Document rollback instead of patching it, unless a test shows data loss.** The generated `column_exists?` guards suggest that a rollback drops the signals table and leaves the two columns in place.
- KTD3. **Permanent test inside a savepoint.** It reduces the test schema to its 0.6 shape, inserts rows directly, migrates, then drives the rows with the real executor. The gem's models share the main connection, so a separate database would not exercise them.

### Assumptions

- Versions 0.10.x through 0.11.1 of the template land first, as the request says.

## Implementation Units

### U1. Upgrade and schema

- **Goal:** install 0.9.0 with its migration. (R1, KTD1)
- **Files:** `Gemfile`, `Gemfile.lock`, `db/migrate/*_add_signals_support_to_geneva_drive.rb`, `db/schema.rb`, `config/initializers/geneva_drive.rb`
- **Verification:** the lockfile diff names only `geneva_drive`; schema load and migration agree.

### U2. Stored-data proof

- **Goal:** prove R2 and the migration half of R3. (KTD2, KTD3)
- **Files:** `test/migrations/geneva_drive_migration_test.rb`, `test/workflows/geneva_drive_smoke_test.rb`
- **Execution note:** establish the seeded rows by running 0.6.0 itself once in scratch, so the fixture is not invented.
- **Test scenarios:**
  - A paused workflow with a failed step resumes and finishes.
  - A workflow paused with a scheduled step resumes that same execution.
  - A workflow with a scheduled step runs it and finishes.
  - A workflow stuck `in_progress` is recovered by housekeeping and finishes.
  - Migration down, then up again, keeps every workflow and step execution row.

### U3. Documentation and record

- **Goal:** R3 and R4.
- **Files:** `docs/modules/geneva_drive.md`, `docs/changelog/0.11.2-001-geneva-drive-0-9.md`, `CHANGELOG.md`, `.template-manifest.yml`
- **Test expectation:** none -- covered by the existing template manifest and changelog tests.

## Verification Contract

- `bin/rails test test/workflows/geneva_drive_smoke_test.rb test/migrations/geneva_drive_migration_test.rb test/jobs/recurring_schedule_test.rb test/template`
- `bin/rubocop` on the changed Ruby files

## Definition of Done

- All units verified, the plan's requirements met, and an open non-draft pull request against `main`.
