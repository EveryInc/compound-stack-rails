# frozen_string_literal: true

require "test_helper"
require_relative "../test_helpers/screen_test_helper"

# The screens of the phone, run here by the same Ruby the phone compiles. A phone
# holds one person's notes, so these tests do too.
class NotesScreenTest < ActiveSupport::TestCase
  include ScreenTestHelper

  setup { notes(:theirs).delete }

  test "lists the notes, the one changed last on top, each a way to its own screen" do
    newer = users(:one).notes.create!(title: "Newer")
    draw NotesScreen.new

    assert_equal [ "Newer", "Mine" ], nodes("row").map { |row| words_in(row).first }
    assert_equal [ "note", { "id" => newer.id } ], [ nodes("row").first.props["link"], nodes("row").first.link_params ]
    assert_equal [ newer.updated_at.utc.iso8601(6) ], flatten(nodes("row").first).select { |node| node.kind == "date" }.map(&:text)
    assert_equal "true", nodes("list").first.props["refresh"]
  end

  test "an empty list says what to do" do
    Note.delete_all
    draw NotesScreen.new

    assert_empty nodes("row")
    assert_equal 1, nodes("text").count { |node| node.text.start_with?("No notes yet") }
  end

  test "a list has an end" do
    200.times { |index| users(:one).notes.create!(title: "Note #{index}") }
    draw NotesScreen.new

    assert_equal NotesScreen::MOST, nodes("row").size
  end

  test "the app's own way out is part of the list" do
    draw NotesScreen.new
    assert_equal 1, nodes("swift", "SignOut").size
  end

  test "swiping a note away deletes it" do
    draw NotesScreen.new
    swipe = nodes("swipe", "Delete").first
    NotesScreen.new.perform(swipe.action, swipe.args, {})

    assert_empty Note.all
    assert_nothing_raised { NotesScreen.new.perform(swipe.action, swipe.args, {}) }
  end

  test "a note is made from what was typed, on a phone that does not know whose it is" do
    draw NotesScreen.new
    assert_equal [ "title" ], nodes("field").map { |field| field.props["name"] }

    on_a_phone { NotesScreen.new.perform(nodes("button", "Add").first.action, {}, { "title" => " Milk " }) }
    assert_equal [ [ "Milk", nil ] ], Note.where.not(id: notes(:mine).id).pluck(:title, :user_id)
  end

  test "nothing typed makes no note, and opening the screen writes nothing" do
    assert_no_difference -> { Note.count } do
      on_a_phone { NotesScreen.new.perform("add", {}, { "title" => "  " }) }
      NotesScreen.new.perform("open", {}, {})
    end
  end

  private

  # What `server_only` adds is not in the phone's build. A test can only leave
  # out the owner the server asks for.
  def on_a_phone
    presence = Note.validators_on(:user)
    assert presence.any?, "the server asks for an owner"
    Note.class_eval { alias_method :checked_save, :save }
    Note.define_method(:save) { |**options| title.present? && checked_save(**options, validate: false) }
    yield
  ensure
    Note.class_eval do
      remove_method :save
      remove_method :checked_save
    end
  end
end
