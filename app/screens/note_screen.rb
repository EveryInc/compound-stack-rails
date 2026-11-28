# One note, opened with its `id`, to read and to change.
class NoteScreen < InstantRecord::Native::Screen
  def body
    note = find
    if note.nil?
      navigation(title: "") { text "This note is not on this phone.", tone: "secondary" }
      return
    end

    navigation title: note.title do
      list refreshable: true do
        text note.body.to_s
        section "Title" do
          field "title", label: note.title
        end
        section "Text" do
          field "body", label: "Write something", multiline: true
        end
        button "Save", action: "save"
      end
    end
  end

  # An empty field takes nothing away: the phone empties every field after an
  # action, so an empty one is one nobody typed in.
  def perform(action, _args, values)
    note = find
    return if note.nil? || action != "save"

    title = values.fetch("title", "").strip
    words = values.fetch("body", "").strip
    note.title = title unless title.empty?
    note.body = words unless words.empty?
    note.save
  end

  private

  def find = Note.find_by(id: param("id"))
end
