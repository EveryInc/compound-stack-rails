# The first screen of the native app: your notes, the one changed last on top.
# Drawn from the database on the phone (docs/modules/instant_record.md).
class NotesScreen < InstantRecord::Native::Screen
  # A list is drawn whole, and drawn again after every tap.
  MOST = 200

  def body
    notes = Note.order(updated_at: :desc).limit(MOST).to_a
    navigation title: "Notes" do
      list refreshable: true do
        notes.each do |note|
          row id: note.id.to_s, link: "note", params: { "id" => note.id.to_s } do
            text note.title, style: "headline", lines: 1
            date note.updated_at.utc.iso8601(6), style: "caption", tone: "secondary"
            swipe "Delete", action: "delete", args: { "id" => note.id.to_s }, role: "destructive", image: "trash"
          end
        end
        text "No notes yet. Write the first one below.", tone: "secondary" if notes.empty?
        # A view of the generated app (lib/generators/native_app).
        swift "SignOut"
      end
      bottom do
        field "title", label: "New note"
        button "Add", action: "add", image: "send"
      end
    end
  end

  def perform(action, args, values)
    case action
    when "add" then add_note(values.fetch("title", "").strip)
    when "delete" then delete_note(args.fetch("id", ""))
    end
  end

  private

  def add_note(title)
    note = Note.new
    note.title = title
    note.save
  end

  def delete_note(id)
    note = Note.find_by(id: id)
    note.destroy unless note.nil?
  end
end
