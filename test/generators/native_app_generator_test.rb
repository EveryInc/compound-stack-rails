# frozen_string_literal: true

require "test_helper"
require "generators/native_app/native_app_generator"

class NativeAppGeneratorTest < Rails::Generators::TestCase
  tests NativeAppGenerator

  # A folder per worker: these tests run beside each other.
  setup do
    self.destination_root = Rails.root.join("tmp/native_app_generator/#{Process.pid}").to_s
    prepare_destination
  end

  teardown { FileUtils.rm_rf(destination_root) }

  APP = "native/ios/Shop"

  test "writes an app that signs in, and its project" do
    run_generator %w[Shop --screen notes --server https://shop.example.com]

    assert_file "#{APP}/Shop/ShopApp.swift" do |swift|
      assert_includes swift, "struct ShopApp: App"
      assert_includes swift, %(?? "https://shop.example.com")
      assert_includes swift, %(Route("notes"))
      assert_includes swift, %("/instant_record")
      assert_includes swift, %(views.register("SignOut"))
      refute_includes swift, "<%"
    end
    assert_file "#{APP}/Shop/LibraryEngine.swift", /ir_boot/
    project = File.read(File.join(destination_root, APP, "Shop.xcodeproj/project.pbxproj"))
    %w[ShopApp.swift Account.swift SignIn.swift LibraryEngine.swift].each do |file|
      assert_path_exists File.join(destination_root, APP, "Shop", file)
      assert_includes project, file
    end
    refute_match(/DEVELOPMENT_TEAM = \w/, project)
  end

  test "the session is kept in the Keychain of this device, and no redirect takes it along" do
    run_generator %w[Shop]

    assert_file "#{APP}/Shop/Account.swift" do |swift|
      assert_includes swift, "kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly"
      assert_includes swift, "url.host() == server.host()"
      assert_includes swift, "delegate: StayHere()"
      assert_includes swift, "X-XSRF-TOKEN"
    end
  end

  test "a session that ended is told from a door the module keeps shut" do
    run_generator %w[Shop]

    assert_file "#{APP}/Shop/ShopApp.swift" do |swift|
      asked = swift[/\["\/bootstrap".*?\]/].scan(/"([^"]+)"/).flatten
      assert_equal SyncSession::DOORS.keys.sort, asked.sort
    end
  end

  test "a bad name or address writes nothing" do
    [ %w[shop], %w[Shop --server http://shop.example.com], %w[Shop --server shop], %w[Shop --server http://127.0.0.1:3100], [ "Shop", "--screen", "../x\"; y" ], [ "Shop", "--server", "https://a.example/\"; x" ],
      %w[Shop --server https://shop.example.com/path] ].each do |arguments|
      capture(:stderr) { run_generator arguments }
      assert_no_file APP
    end
  end
end
