# Module: instant_record

Native iOS apps whose models and screens are this app's own Ruby, built on
[InstantRecord](https://github.com/kieranklaassen/instant_record) 0.3. This is
the recommended way to go native from this template.
[ruby_native](ruby_native.md) remains for an app that wants its web pages in a
native shell.

**Read this first.** InstantRecord calls itself a proof of concept, and its
compilers are experimental. A model marked syncable and the sync server are
plain Rails. The compiled app is not: it needs four tools at exact versions, and
the gem reports nothing signed or run on a phone. Neither has this module: what
ran is under [What was run](#what-was-run).

## What this module is

- **Syncable models.** A model that includes `InstantRecord::Syncable` is copied
  to a SQLite database on the phone, and what is written there comes back when
  there is a connection. The phone opens and works with none.
- **Screens in Ruby** (`app/screens`), drawn with stock iOS controls. On the phone
  they are compiled; here they run as Ruby, which is how they are tested.
- **Three doors behind the sign-in.** `SyncSession`
  (`config/initializers/instant_record.rb`) is a route constraint: it reads the
  signed session cookie, as the pages do, and lets bootstrap, events and
  mutations through. Everyone else, and every other controller of the gem, gets
  404. The doors are an allowlist because the gem's sync notices ask no one who
  they are.
- **An allowlist of models**, `InstantRecord.sync(Note)`.
- **One example**, `Note`: a title and a text, its owner's and nobody else's.
  Replace it.
- **An iOS app that signs in** (`bin/native app`). The gem's generator writes an
  app with no sign-in. This one signs in with the web app's form and CSRF token,
  keeps the session cookie in the Keychain, and sends it with each sync request.
  No token and no endpoint were added. It follows no redirect, so the cookie goes to
  no other host.

This is not a JSON API for pages, and the rule against one stands: a page is
given its props by a controller, and nothing in `app/frontend` calls these doors.

## Files (the module boundary)

- `Gemfile`: `gem "instant_record", "~> 0.3.0"`
- `config/initializers/instant_record.rb`: `SyncSession`, `scope_from`,
  `authenticate_request`, the allowlist
- `config/application.rb`: `mount_path = false`, `sse_window_seconds = 0`
- `config/routes.rb`: the constrained mount and `local_first :notes`
- `config/initializers/filter_parameter_logging.rb`: `:mutations`
- The example: `app/models/note.rb`, `has_many :notes` in `app/models/user.rb`,
  `db/migrate/*_create_notes.rb`, `app/screens/`, `test/fixtures/notes.yml`
- The gem's own migrations, which `db:migrate` runs from the gem
- `bin/native`, `native/Gemfile` (compile step only), `lib/generators/native_app/`
- `.gitignore` and `.dockerignore`: `/native/…` and the toolchain file
- With **webmcp**: `config.x.webmcp.origin_trial_tokens` in
  `config/initializers/webmcp.rb` and the layout, because the layout is compiled
- Tests: `test/integration/instant_record_sync_test.rb`, `test/models/note_test.rb`,
  `test/screens/`, `test/test_helpers/screen_test_helper.rb`,
  `test/native_island_test.rb`, `test/generators/native_app_generator_test.rb`

Depends on **auth** (`Session`, the signed `session_id` cookie, `POST /session`) and
**frontend** (Inertia's `XSRF-TOKEN` cookie).

## Adopt into an existing app

1. Rails 8.1, Ruby 3.3 or newer, SQLite or PostgreSQL. Add the gem and
   `bundle install`.
2. Set `config.instant_record.mount_path = false` and
   `config.instant_record.sse_window_seconds = 0` in `config/application.rb`. In an
   initializer it is too late: the gem would mount itself with no constraint.
3. Copy `config/initializers/instant_record.rb`, the constrained mount and the
   `local_first` line, and add `:mutations` to the filtered parameters. If the app's
   session is not a `Session` row named by a signed `session_id` cookie, change
   `SyncSession.find` to what the app's own sign-in does.
4. Copy the example, or make a model on its pattern: a string id,
   `server_version`, `sync_state`, a **string** owner column with no foreign key,
   `sync_scope` on it, and, in `server_only`, a required owner and an
   `upcast_outbox` that keeps the columns a phone may set. List it in
   `InstantRecord.sync`.
5. Migrate a database that is already up to date:
   `bin/rails db:migrate`, **not** on an empty one. The gem's migrations carry
   dates from July 2026. A new database loads the old `db/schema.rb` first, and
   Rails then takes every older migration as run, so the gem's tables are never
   made (`no such table: instant_record_changes`). Where that happened, move
   `db/schema.rb` aside, drop the development database, migrate, and keep the new
   tables of the schema that is written. A server already in production has run
   none of them and is not affected.
6. With **webmcp**, set `config.x.webmcp.origin_trial_tokens` in its initializer and
   read it in the layout. Anything else the layout names that is not a gem's
   helper has to be reachable without an initializer too, or the compile stops
   with `no known method`.
7. Copy `bin/native`, `native/Gemfile`, `lib/generators/native_app/`, the ignore
   lines and the tests. `lib/generators` must be in
   `config.autoload_lib(ignore:)`. `native/Gemfile` reads the app's: the gem has to be on a
   line of its own that begins `gem "instant_record"`, outside any group, and a `path:` gem
   has to be named by an absolute path.
8. Add `instant_record: "<template_version>"` to `.template-manifest.yml`.

## Build the iOS app

On an Apple silicon Mac with Xcode and an iOS simulator:

1. Install the compilers the gem names, at its versions
   (`$(bundle show instant_record)/compiled/README.md`): Spinel `7c56323d2`, Roundhouse
   `b937108ce`, the SQLite amalgamation. The native build does not use the WASI SDK
   or Node.
2. Write their paths in `config/instant_record_toolchain.env`, which git ignores, or
   point `INSTANT_RECORD_TOOLCHAIN` at such a file. The gem's
   `compiled/toolchain.env.example` has the names. `bin/native doctor` checks them;
   its one complaint here, `schema:lockfile`, stops no build.
3. ```sh
   bin/native app Notes --server http://localhost:3100
   bin/native build iphonesimulator
   xcodebuild -project native/ios/Notes/Notes.xcodeproj -scheme Notes \
     -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath tmp/ios build
   xcrun simctl boot "iPhone 17"
   xcrun simctl install booted tmp/ios/Build/Products/Debug-iphonesimulator/Notes.app
   xcrun simctl launch booted com.example.Notes
   ```

   Run `bin/dev`, make a user, and sign in with it. `-server http://localhost:3000`
   after the launch command names another server. Only localhost may be plain http.
   The first compile takes about two minutes.

After a change to a syncable model or a screen: `bin/native build`, then `xcodebuild`.
After adding a Swift file to `native/ios/Notes/Notes`: `bin/native app Notes --force`,
which also writes the template's files again. Keep your own Swift in files of
your own, or stop generating and commit the app.

**The app is not committed.** Its Xcode project holds a relative path to where
the gem is installed, so it is right on one Mac only. `native/ios/` is ignored and
made again by the generator.

**`native/Gemfile`** is the app's Gemfile with `instant_record` at a commit of its main
branch. The 0.3.0 release does not compile with the compilers it names (`constant
not supported: NativeHost`); that commit does, and has the same migrations. Servers
and tests keep the release. Delete the file when a release compiles.

A device, signing and the App Store are outside this module.

## Verify adoption

- `bin/rails test test/integration/instant_record_sync_test.rb test/models/note_test.rb
  test/screens test/native_island_test.rb test/generators/native_app_generator_test.rb`
- Signed out, `curl -i localhost:3100/instant_record/bootstrap` is 404.
- On a Mac with the compilers: the app above lists a note made on the server, and
  a note added in it with the server stopped is on the server after it is back.

CI runs the Ruby half. It cannot compile for iOS.

## What was run

On macOS 27 (arm64), Xcode 27.2, an iPhone 17 simulator on iOS 27.2, against a
development server on SQLite: a wrong password is refused; a person signs in, sees
a note made on the server, adds one and edits one, and both reach the server; with
the server stopped the app opens, lists and adds, and the note arrives once the
server is back; a session ended on the server asks for the same person's
password and keeps the notes; signing out ends the session on the server, and the
next person sees none of the notes. The libraries and the app also build for
`iphoneos`, unsigned.

**Not run:** nothing was signed or put on a phone. No production server, no
PostgreSQL, no other iOS version, no upgrade of an app that is already installed.
Switching the server of an installed app with `-server`
erases what the phone holds, sent or not. The simulator run was made by hand with throwaway UI tests; the template ships none.

## Gotchas

- **Name no private method of a screen `add`, `act`, `inside` or `typed`.** They are
  the gem's own, and a screen that has one draws nothing.
- **A screen is compiled.** Blocks, `case` and strings: no `method_missing`, no `send`
  to a computed name, only strings in `params` and `args`.
- **A row with no owner is everyone's.** `sync_scope` sends it to all. The model
  refuses one; `insert_all` and SQL do not ask the model.
- **The owner column is a string** because the gem compares it with the request's
  scope as one. A join to `users` on PostgreSQL needs a cast.
- **A change with no owner is nobody's here.** The gem logs a destroy of an id it does
  not know with no scope and sends it to everyone, whatever the id says. The initializer
  gives such a change a scope nobody has.
- **What no phone sends is a 403** (`SyncSession.well_formed?`): the gem answers it with an
  exception, or keeps it forever. There is no rate limit on the doors.
- **The change log is never pruned**, and a new cursor reads all of a person's part of it
  at once. It holds each version of each note. A
  destroyed note's words go with it; the ledger of applied mutations
  (`instant_record_applied_mutations`) may keep a note as it stood when a write to it
  was refused.
- **An app in front asks for changes every five seconds**
  (`SyncSchedule.Pace(poll: 5)` in the app). The gem's event stream is off: it follows
  redirects with the cookie, and a held stream takes a Puma thread per phone.
- **A door that answers 404 or 401 means the session ended**, so the app asks to sign in
  again. A server that was rolled back to one without this module does the same. The
  cookie is kept and tried again when the app is next opened.
- **A sign-out on the phone takes what was not sent.** It asks first. The library
  boots once in a process, so the app has to be closed before the next person
  signs in.
- **The gem's dev mode stays off.** `native_dev` runs a screen on the server with no
  one signed in, over everyone's rows. Its doors are not in the allowlist.
- **`sync_file`, shells and history pages (`sync_window`)** need their doors opened in
  `SyncSession::DOORS`, after reading what those controllers check.
