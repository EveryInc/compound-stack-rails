# frozen_string_literal: true

require "test_helper"

class NoteTest < ActiveSupport::TestCase
  test "a note needs a title and an owner" do
    note = Note.new(body: "x")

    refute note.valid?
    assert_equal %i[title user], note.errors.attribute_names.sort
    assert note.tap { |it| it.assign_attributes(title: "x", user: users(:one)) }.save
    assert_match(/\A\h{8}-/, note.id)
  end

  test "a note of no one is refused, because it would sync to everyone" do
    assert_raises(ActiveRecord::RecordInvalid) { Note.create!(title: "Everyone's") }
    assert_raises(ActiveRecord::RecordInvalid) { notes(:mine).update!(user_id: nil) }
  end

  test "how long it may be is the server's to say" do
    assert notes(:mine).tap { |note| note.title = "x" * 201 }.invalid?
    assert notes(:mine).tap { |note| note.body = "x" * 20_001 }.invalid?
  end

  test "what is written on the server is logged for its owner's phone" do
    note = users(:one).notes.create!(title: "Logged")
    note.update!(body: "More")

    assert_equal [ [ "create", 1, users(:one).id.to_s ], [ "update", 2, users(:one).id.to_s ] ],
                 changes(note).pluck(:operation, :version, :scope)
  end

  test "a destroyed note leaves its id in the log and not its words" do
    note = users(:one).notes.create!(title: "Gone", body: "a secret")
    note.destroy!

    assert_equal [ [ "destroy", {} ] ], changes(note).pluck(:operation, :attributes_payload)
  end

  test "a person's notes go with them" do
    note = users(:two).notes.create!(title: "Gone too")
    users(:two).destroy!

    refute Note.exists?(note.id)
    assert_equal [ "destroy" ], changes(note).pluck(:operation)
  end

  private

  def changes(note) = InstantRecord::Change.where(record_type: "Note", record_id: note.id).order(:id)
end
