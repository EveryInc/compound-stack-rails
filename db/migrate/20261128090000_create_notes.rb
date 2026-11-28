# The instant_record module's example (docs/modules/instant_record.md). The
# phone's table is made from this migration too: keep it to literal columns.
class CreateNotes < ActiveRecord::Migration[8.1]
  def change
    create_table :notes, id: :string do |t|
      # The owner's id as a string, with no foreign key and nothing against null:
      # a phone has no users and makes a note before the server says whose it is.
      # The model refuses one without an owner on the server.
      t.string :user_id
      t.string :title, null: false
      t.text :body
      t.integer :server_version, default: 0, null: false
      t.string :sync_state, default: "synced", null: false
      t.timestamps
    end
    add_index :notes, :user_id
  end
end
