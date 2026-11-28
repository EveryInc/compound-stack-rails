---
artifact_contract: ce-unified-plan/v1
product_contract_source: ce-plan-bootstrap
execution: code
type: fix
title: Sign-out history, return address, and session rows - Plan
date: 2026-11-28
---

# Sign-out history, return address, and session rows - Plan

## Goal Capsule

- **Objective:** Signing out clears the browser's page history, signing in lands on a page that can be opened, and signing in again replaces the browser's previous session.
- **Means:** Small changes in `SessionsController`, `terminate_session`, `request_authentication` and `start_new_session_for` (KTD1, KTD2, KTD3).
- **Authority:** The request, then `AGENTS.md`, then this plan.
- **Stop conditions:** A fix that needs a dependency or lockfile change.
- **Execution profile:** One PR, merged by the owner.

## Product Contract

### Summary

Three small changes to the `auth` module, with tests and a template 0.12.0 record.

### Problem Frame

Sign-out does not ask Inertia to clear its history. The return address is stored for every verb, although sign-in always redirects with a GET. Signing in again adds a session row and leaves the earlier one.

### Requirements

- R1. Sign-out redirects to sign-in with 303, and the next Inertia page carries `clearHistory: true`, also when the session row is already gone.
- R2. The return address is stored for GET requests only.
- R3. Starting a session removes the row the browser's cookie pointed to; every other row stays.
- R4. The change is recorded as template 0.12.0 for the `auth` module.

### Scope Boundaries

No dependency, lockfile, schema, or CI change. No change to the cookie or the JSON endpoint, which already overrides `request_authentication`. The `clear_history` flag travels in the Rails session, so `terminate_session` keeps not resetting it.

## Planning Contract

- KTD1. Use the gem's `redirect_to ..., inertia: { clear_history: true }`. 3.22.0 and 3.23.0 both keep it in the session until a render. 3.23.0 leaves the key out when false, so tests assert only `true`.
- KTD2. Guard with `request.request_method == "GET"`, which excludes HEAD; Brakeman warns on a bare `request.get?`.
- KTD3. Find the previous row first, create the new one, then destroy the previous one, so a failed create leaves the browser signed in. A failed password attempt never reaches this code.

## Implementation Units

### U1. Auth changes and tests

- **Goal:** R1, R2, R3.
- **Files:** `app/controllers/sessions_controller.rb`, `app/controllers/concerns/authentication.rb`, `test/controllers/sessions_controller_test.rb`
- **Approach:** KTD1 to KTD3. The app has no gated GET or PATCH action, so the return-address tests draw routes to a small test-only `InertiaController` subclass.
- **Test scenarios:**
  - Sign out, follow the redirect: 303 and `clearHistory` is true.
  - PATCH a gated action, sign in: root.
  - GET a gated page, sign in: that page.
  - HEAD a gated page, sign in: root.
  - Sign in twice in one browser: one row, not the first one.
  - Sign out with the row gone, and with no cookie: 303 and `clearHistory` is true.
  - Sign out without a CSRF token: rejected.
  - Sign in as another user in the same browser: the first user's row goes, others stay.
  - Sign in again: the new row is created before the previous one is removed.
  - Sign in again with a second device's row present: that row survives.
- **Verification:** Each test fails with its own change reverted, except the GET, CSRF and failed sign-in tests, which guard existing behavior.

### U2. Template record

- **Goal:** R4.
- **Files:** `.template-manifest.yml`, `CHANGELOG.md`, `docs/changelog/0.12.0-001-sign-out-history-return-url-session-rows.md`, `docs/modules/auth.md`
- **Dependencies:** U1
- **Approach:** 0.12.0 is provisional; it must be higher than `main` at landing.
- **Test expectation:** none beyond `test/template`.
- **Verification:** `bin/rails test test/template`.

## Verification Contract

- `bin/rails test test/controllers test/template`
- `bin/rubocop` on changed Ruby files

## Definition of Done

Both commands pass, reverting each change fails its tests, no leftover code, and an open PR against `main`.
