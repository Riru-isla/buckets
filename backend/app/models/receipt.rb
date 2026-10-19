# A photo of a receipt that an AI model reads into a proposed expense. The user
# reviews it: accepting creates the expense, rejecting discards the proposal.
# Nothing is created from a receipt without the user's click.
class Receipt < ApplicationRecord
  MAX_PHOTO_SIZE = 15.megabytes

  belongs_to :household
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :expense, optional: true
  has_one_attached :photo

  enum :status, {
    reading: 0,    # waiting for the model
    to_review: 1,  # read: a proposal is waiting for the user
    accepted: 2,   # the user created the expense
    rejected: 3,   # the user discarded it
    failed: 4      # the model couldn't read it (see error)
  }, validate: true

  validates :error, length: { maximum: 255 }
  validate :photo_is_an_image

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  private

  def photo_is_an_image
    return errors.add(:photo, "is missing") unless photo.attached?

    errors.add(:photo, "must be an image") unless photo.blob.content_type.to_s.start_with?("image/")
    errors.add(:photo, "is too big (15 MB at most)") if photo.blob.byte_size > MAX_PHOTO_SIZE
  end
end
