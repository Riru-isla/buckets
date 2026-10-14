# How much of a specific month's income goes to a bucket. Starts as the
# bucket's monthly_amount and can be adjusted for that month only.
class BucketAllocation < ApplicationRecord
  belongs_to :month
  belongs_to :bucket

  validates :bucket_id, uniqueness: { scope: :month_id }
  validates :amount, numericality: { greater_than_or_equal_to: 0, less_than: Bucket::MAX_AMOUNT }
  validate :same_household
  validate :month_is_open, on: :update

  private

  def same_household
    return unless month && bucket

    errors.add(:bucket, "must belong to the same household as the month") if month.household_id != bucket.household_id
  end

  def month_is_open
    errors.add(:month, "is closed and can no longer be changed") if month&.closed?
  end
end
