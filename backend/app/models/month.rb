# The budgeting period everything hangs off. A household has exactly one open month;
# closing it opens the next one (see Months::Close).
class Month < ApplicationRecord
  belongs_to :household
  has_many :bucket_allocations, dependent: :destroy
  has_many :buckets, through: :bucket_allocations

  enum :status, { open: 0, closed: 1 }, validate: true

  validates :starts_on, presence: true, uniqueness: { scope: :household_id }
  validate :starts_on_first_day_of_month

  scope :newest_first, -> { order(starts_on: :desc) }

  # Creates the month and snapshots every active bucket's monthly amount into
  # this month's allocations. Later edits to a bucket don't rewrite history.
  def self.open_for!(household, date = Date.current)
    transaction do
      month = household.months.create!(starts_on: date.beginning_of_month)
      household.buckets.active.find_each do |bucket|
        month.bucket_allocations.create!(bucket: bucket, amount: bucket.monthly_amount)
      end
      month
    end
  end

  def ends_on
    starts_on.end_of_month
  end

  # True when the calendar has moved past this (still open) month, so the
  # month-end flow should be offered.
  def needs_closing?(today = Date.current)
    open? && starts_on < today.beginning_of_month
  end

  def total_allocated
    bucket_allocations.sum(:amount)
  end

  private

  def starts_on_first_day_of_month
    errors.add(:starts_on, "must be the first day of a month") if starts_on && starts_on.day != 1
  end
end
