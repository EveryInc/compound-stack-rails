# frozen_string_literal: true

require "generators/instant_record/ios/ios_generator"

# Writes an iOS app for this Rails app's screens (docs/modules/instant_record.md):
#
#   bin/native app Notes --server http://localhost:3100
#
# It is the gem's generator with a sign-in: the sync engine is only there for
# someone who has a session. The app goes to native/ios/<Name>, which git ignores,
# because its Xcode project holds the path of the installed gem on this machine.
class NativeAppGenerator < InstantRecord::Generators::IosGenerator
  # The gem's templates stand behind these.
  source_paths << File.expand_path("templates", __dir__)
  source_paths << InstantRecord::Generators::IosGenerator.source_root
  source_root File.expand_path("templates", __dir__)

  class_option :screen, type: :string, default: "notes", desc: "The first screen, as app/screens names it"
  class_option :server, type: :string, default: "http://localhost:3100", desc: "Where the Rails app answers"

  # An address and nothing after it. Not 127.0.0.1, which the routes send on to localhost.
  SERVER = %r{\A(https://[A-Za-z0-9.-]+(:\d+)?|http://localhost(:\d+)?)\z}

  # Runs before anything is written.
  def check_name
    super
    raise Thor::Error, "Name the screen as app/screens does: notes" unless options[:screen].to_s.match?(/\A[a-z][a-z0-9_]*\z/)
    return if options[:server].to_s.match?(SERVER)

    raise Thor::Error, "Name the server as https://app.example.com, or http://localhost:3100 on this Mac."
  end

  def write_app
    super
    %w[Account SignIn].each { |name| copy_file "#{name}.swift", "#{folder}/#{app_name}/#{name}.swift" }
  end

  def show_next_steps
    say <<~TEXT
      Compile the screens, then build the app:

        bin/native build iphonesimulator
        xcodebuild -project #{folder}/#{app_name}.xcodeproj -scheme #{app_name} -destination 'platform=iOS Simulator,name=iPhone 17' build

      See docs/modules/instant_record.md.
    TEXT
  end
end
