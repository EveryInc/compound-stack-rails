# The instant_record module's example (docs/modules/instant_record.md): a note
# that is on its owner's phone, with or without a connection. Replace it with
# what your app is about.
#
# This file is compiled for the phone too. What only the server may decide
# stands in `server_only`.
class Note < ApplicationRecord
  include InstantRecord::Syncable

  # Only its owner is sent a note or may change it, and the server stamps who
  # that is. A row with no owner would be everyone's: the server refuses one.
  sync_scope :user_id

  validates :title, presence: true

  server_only do
    # What a phone may set. The gem's applier calls any setter a change names.
    CLIENT_COLUMNS = %w[title body].freeze

    belongs_to :user

    validates :title, length: { maximum: 200 }
    validates :body, length: { maximum: 20_000 }

    upcast_outbox { |changes| changes.slice(*CLIENT_COLUMNS) }

    # A destroyed note leaves its id in the change log, for the phones that
    # still have to hear of it, and not its words.
    after_destroy do
      InstantRecord::Change.where(record_type: "Note", record_id: id).where.not(operation: "destroy").delete_all
    end
  end
end
