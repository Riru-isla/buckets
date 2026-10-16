# How much of a specific month's income goes to a bucket. Starts as the
# bucket's monthly_amount (plus anything carried over from the previous month)
# and can be adjusted for that month only.
class BucketAllocation < ApplicationRecord
  # What to do with a bucket's leftover (or overspending) when closing a month:
  #   carry_over: add it to (or take it from) the same bucket next month
  #   to_savings: add it to (or take it from) a savings bucket next month
  #   none:       leave it
  LEFTOVER_ACTIONS = %w[carry_over to_savings none].freeze

  belongs_to :month
  belongs_to :bucket
  belongs_to :leftover_target_bucket, class_name: "Bucket", optional: true

  validates :bucket_id, uniqueness: { scope: :month_id }
  validates :amount, numericality: { greater_than_or_equal_to: 0, less_than: Bucket::MAX_AMOUNT }
  validates :leftover_action, inclusion: { in: LEFTOVER_ACTIONS }, allow_nil: true
  validate :same_household
  validate :month_is_open, on: :update

  # Confirmed spending from this bucket in this month.
  def spent
    month.expenses.confirmed.where(bucket_id: bucket_id).sum(:amount)
  end

  # What's left after confirmed spending (negative = overspent).
  def leftover
    amount - spent
  end

  # Adds a previous month's leftover (or subtracts its overspending). The
  # allocation never goes below zero.
  def receive_carry!(value)
    update!(carried_over: carried_over + value, amount: [ amount + value, 0 ].max)
  end

  private

  def same_household
    return unless month && bucket

    errors.add(:bucket, "must belong to the same household as the month") if month.household_id != bucket.household_id
  end

  def month_is_open
    errors.add(:month, "is closed and can no longer be changed") if month&.closed?
  end
end
