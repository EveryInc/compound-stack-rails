---
title: InstantRecord Native iOS Module - Plan
type: feat
date: 2026-11-28
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-plan-bootstrap
execution: code
---

# InstantRecord Native iOS Module - Plan

## Goal Capsule

- **Objective:** A developer can turn an app made from this template into a native iOS app that works offline and syncs each person's own rows, and can adopt that without taking the rest of the template.
- **Means:** an `instant_record` module on the `instant_record` gem (KTD1, KTD2).
- **Authority:** Kieran's request, then this repository's module, manifest and changelog conventions, then the gem's own documentation.
- **Execution profile:** one PR, template version 0.13.0 (open pull requests hold 0.10.0 to 0.12.0).
- **Stop conditions:** stop if the sync routes would need a second credential, a change to how sessions are made, or an unauthenticated route.
- **Tail ownership:** LFG owns review, commits, the PR and CI. Kieran merges.

## Product Contract

### Summary

Rails models marked syncable are copied to a SQLite database on the phone and back. Screens written in Ruby are compiled into the app and drawn with stock iOS controls. The module brings the gem, its engine behind the session sign-in, one example (notes) and a generator that writes an iOS app which can sign in.

### Problem Frame

The only native path in the template is `ruby_native`, a paid product documented without code. The gem's own generated iOS app has no sign-in, so it cannot reach an engine that requires one.

### Key Decisions

- **InstantRecord is the recommended native path.** (session-settled: user-directed — chosen over ruby_native as the recommended path: InstantRecord has fully native elements and offline support, and Kieran prefers it.) Governs R9.
- **`ruby_native` stays, working and documented.** (session-settled: user-directed — chosen over removing it: the request says not to remove it in this change.) Governs R9.

### Requirements

- R1. The engine is mounted at `/instant_record` for a signed-in session only. A visitor gets 404 from every route.
- R2. Only the sync doors a phone uses answer: bootstrap, events, mutations, records. The gem's other controllers stay closed, because not all of them scope by person.
- R3. Only models named in an allowlist sync. A write to any other model is rejected.
- R4. A person is sent, and may change, only their own notes. A phone may set only `title` and `body`; the owner is the signed-in user.
- R5. Two Ruby screens list and edit notes, and run as Ruby in tests.
- R6. `bin/rails g native_app Name` writes an iOS app that signs in through the existing sign-in form endpoint, with its CSRF check, and syncs with that session.
- R7. The compiled island holds the example and the app's base classes, and no other model, controller or screen; a test says so.
- R8. The module doc states honestly that the gem is a proof of concept, and what was and was not run.
- R9. Docs recommend the module for native; `ruby_native` points to it and keeps its content.
- R10. Manifest, changelog entry, `CHANGELOG.md`, registry, `AGENTS.md`, `README.md`, `CONCEPTS.md` are updated.

### Scope Boundaries

Not in this change: the browser build, Android, push, App Store or device signing, background sync, removing `ruby_native`.

## Planning Contract

### Key Technical Decisions

- KTD1. **One module key, `instant_record`.** The server half alone has no reader here, and the iOS half cannot run without it.
- KTD2. **The server runs the released `~> 0.3.0`; the compile step may use a pinned later commit.** Release 0.3.0 does not compile with the toolchain its README pins; the gem's main has the fixes since 06b9c62, with no new migrations. Prefer a separate Gemfile for the native build over patching the gem. Confirm during U4 that plain 0.3.0 fails before adding it.
- KTD3. **The generated Xcode project is not committed.** It holds a relative path to wherever the gem is installed, so it differs per machine. The generator and its Swift templates are committed instead.
- KTD4. **Sign-in uses the existing session.** The app reads the CSRF cookie from the sign-in page, posts the form, and keeps `session_id` in the Keychain. No token and no new endpoint.
- KTD5. **Ownership by `sync_scope :user_id`**, with a string column and `scope_from` reading the session's user. The change log then carries the owner, so another person's changes are not sent at all; with `syncable_to` alone every note's id would reach everyone as an empty destroy. The server refuses a note with no owner, because an ownerless row belongs to everyone. `partition_from` returns nothing: its default is client-chosen.
- KTD6. **`notes.user_id` has no foreign key and may be null in the database**; the server validates the owner. A phone has no users table and creates a note before anyone has stamped it.
- KTD7. **`sse_window_seconds = 0`.** A held stream takes a Puma thread.
- KTD8. **A client's change is cut to `title` and `body`** by an always-on `upcast_outbox`: the gem's applier otherwise calls any setter named.
- KTD9. **`mount_path = false` in `config/application.rb`.** Otherwise the gem appends a second, ungated mount behind the constraint.
- KTD10. **The island is declared with `local_first :notes`.** Without it the whole app is compiled.
- KTD11. **Doors are matched by verb and exact `path_info`**, which is already shifted when the constraint runs.
- KTD12. **Note contents are filtered from logs (`mutations`) and the change log loses them when a note is destroyed.**
- KTD13. **The dev mode (`native_dev`) stays closed.** Its screens run with no identity.

### Assumptions

- The example is a notes list; an adopting app replaces it.
- Signing out on the phone revokes the session and deletes the phone's database. The compiled library boots once per process, so the app asks to be opened again before another sign-in. A sync door that answers 404 means the session ended: the app asks to sign in again and keeps what waits for the same person.

### Risks

- The compiler toolchain is pinned and experimental. Mitigation: exact commits in the doc, and CI tests only Ruby.
- The change log grows without pruning. Documented.

## Implementation Units

### U1. Gem, engine, gate

- **Goal:** R1, R2, R3. **Files:** `Gemfile`, `config/application.rb`, `config/initializers/instant_record.rb`, `config/routes.rb`, `db/schema.rb`.
- **Approach:** a route constraint that requires a session and an allowlisted door; `authenticate_request` sets `Current.session` from the same signed cookie.
- **Test scenarios** (`test/integration/instant_record_sync_test.rb`): every engine route is 404 for a visitor and for a destroyed session; closed doors are 404 signed in; a mutation on `User` is rejected; the allowlist holds exactly `Note`.
- **Verification:** that test file; removing the constraint or allowlist makes it fail.

### U2. Example model

- **Goal:** R4. **Files:** `app/models/note.rb`, `app/models/user.rb`, `db/migrate/*_create_notes.rb`, `test/models/note_test.rb`, fixtures.
- **Test scenarios:** bootstrap and events hold only own notes; create is stamped; a claimed `user_id` is ignored; another person's note answers as missing; update and destroy own; replay is one write; form-encoded post is 415; signing out stops sync.

### U3. Screens

- **Goal:** R5, R7. **Files:** `app/screens/notes_screen.rb`, `app/screens/note_screen.rb`, `test/screens/*`, `test/native_island_test.rb`.
- **Test scenarios:** list order, empty state, link params, add, delete, edit, blank edit, missing note.

### U4. iOS generator and build

- **Goal:** R6. **Files:** `lib/generators/native_app/**`, `test/generators/native_app_generator_test.rb`, `.gitignore`, `.dockerignore`, native build Gemfile when KTD2 holds.
- **Test scenarios:** generated tree holds the app, sign-in and project; a server URL option is written; no generated file holds a secret or team; a bad name is refused.
- **Verification:** on this Mac: compile, `xcodebuild`, launch in the simulator, sign in, add a note, find it on the server, edit offline. Record what ran.

### U5. Documentation

- **Goal:** R8, R9, R10. **Files:** `docs/modules/instant_record.md`, `docs/modules/ruby_native.md`, `docs/modules/README.md`, `docs/changelog/0.13.0-001-add-instant-record-module.md`, `CHANGELOG.md`, `.template-manifest.yml`, `AGENTS.md`, `README.md`, `CONCEPTS.md`.

## Verification Contract

- `bin/rails test`, `bin/rubocop`, `bin/brakeman --no-pager`, `bin/bundler-audit`, `bin/rails zeitwerk:check`, `npm run check`.
- Simulator run as in U4.
- `git grep` finds no private name, local path or secret.

## Definition of Done

Every requirement is met, the tests fail without the wiring, what was not run is named, and abandoned attempts are out of the diff.
