# A photo of a receipt that an AI model reads into a proposed expense. The user
# reviews it: accepting creates the expense, rejecting discards the proposal.
# Nothing is created from a receipt without the user's click.
#
# Accepted receipts stay with their expense (proof of purchase). Rejected ones
# can be undone for REJECTED_KEPT_FOR, then a daily job deletes them and their
# photo: there's no expense behind them, and receipts can show card details.
class Receipt < ApplicationRecord
  MAX_PHOTO_SIZE = 15.megabytes
  REJECTED_KEPT_FOR = 7.days
  # Still "reading" after this long: the job was lost (e.g. the server restarted)
  # or the model hangs, so it may be read again or rejected.
  STUCK_AFTER = 5.minutes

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
  scope :expired_rejections, -> { rejected.where(rejected_at: ...REJECTED_KEPT_FOR.ago) }

  def reject!
    update!(status: :rejected, rejected_at: Time.current)
  end

  # Undoes a rejection: back to review, or to "couldn't read" if nothing was read.
  def restore!
    update!(status: proposal ? :to_review : :failed, rejected_at: nil)
  end

  def stuck?
    reading? && updated_at < STUCK_AFTER.ago
  end

  # Waiting for the user, or stuck: it can be read again or rejected.
  def actionable?
    to_review? || failed? || stuck?
  end

  # When a rejected receipt is deleted for good (nil otherwise).
  def deleted_on
    (rejected_at + REJECTED_KEPT_FOR).to_date if rejected? && rejected_at
  end

  private

  def photo_is_an_image
    return errors.add(:photo, "is missing") unless photo.attached?

    errors.add(:photo, "must be an image") unless photo.blob.content_type.to_s.start_with?("image/")
    errors.add(:photo, "is too big (15 MB at most)") if photo.blob.byte_size > MAX_PHOTO_SIZE
  end
end
