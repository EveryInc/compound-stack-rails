# frozen_string_literal: true

require "test_helper"
require_relative "../test_helpers/screen_test_helper"

class NoteScreenTest < ActiveSupport::TestCase
  include ScreenTestHelper

  setup { @note = notes(:mine) }

  test "shows the note and a field for each thing that can be changed" do
    draw screen

    assert_equal "Mine", nodes("navigation").first.props["title"]
    assert_includes nodes("text").map(&:text), "Written by one"
    assert_equal %w[title body], nodes("field").map { |field| field.props["name"] }
    assert_equal "save", nodes("button", "Save").first.action
  end

  test "saves what was typed" do
    screen.perform("save", {}, { "title" => " Changed ", "body" => "Other words" })

    assert_equal [ "Changed", "Other words" ], @note.reload.values_at(:title, :body)
  end

  test "an empty field takes nothing away" do
    screen.perform("save", {}, { "title" => " ", "body" => "Only the text" })

    assert_equal [ "Mine", "Only the text" ], @note.reload.values_at(:title, :body)
  end

  test "opening it writes nothing" do
    assert_no_changes -> { @note.reload.server_version } do
      screen.perform("open", {}, { "title" => "x" })
    end
  end

  test "a note that is not on this phone says so" do
    gone = NoteScreen.new({ "id" => "gone" })
    draw gone

    assert_equal 1, nodes("text", "This note is not on this phone.").size
    assert_nothing_raised { gone.perform("save", {}, { "title" => "x" }) }
  end

  private

  def screen = NoteScreen.new({ "id" => @note.id })
end
