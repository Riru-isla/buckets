# The budgeting period everything hangs off. A household has exactly one open month;
# closing it opens the next one (see Months::Close).
class Month < ApplicationRecord
  belongs_to :household
  has_many :bucket_allocations, dependent: :destroy
  has_many :buckets, through: :bucket_allocations
  has_many :income_entries, dependent: :destroy
  has_many :expenses, dependent: :delete_all

  enum :status, { open: 0, closed: 1 }, validate: true

  validates :starts_on, presence: true, uniqueness: { scope: :household_id }
  validates :opened_on, presence: true

  # Unless told otherwise, a month starts on its 1st.
  before_validation { self.opened_on ||= starts_on }
  validate :starts_on_first_day_of_month

  scope :newest_first, -> { order(starts_on: :desc) }

  # opened_on: the day it actually started (its paycheck arrived), which may be
  # before the 1st; starts_on (always the 1st) names the month.
  #
  # Creates the month and snapshots every active bucket's monthly amount and
  # every active income source's expected amount, and adds an *expected* copy
  # of every active recurring expense. Later edits to buckets or sources don't
  # rewrite history.
  def self.open_for!(household, date = Date.current, opened_on: Date.current)
    transaction do
      month = household.months.create!(starts_on: date.beginning_of_month, opened_on: opened_on)
      household.buckets.active.find_each do |bucket|
        month.bucket_allocations.create!(bucket: bucket, amount: bucket.monthly_amount)
      end
      household.income_sources.active.find_each do |source|
        month.income_entries.create!(income_source: source, expected_amount: source.expected_amount)
      end
      household.recurring_expenses.active.where(bucket: household.buckets.active).find_each do |recurring|
        recurring.expected_expense_for(month)&.save!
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

  def expected_income
    income_entries.sum(:expected_amount)
  end

  # Only counts money that has actually arrived.
  def real_income
    income_entries.sum(:real_amount)
  end

  def total_spent
    expenses.confirmed.sum(:amount)
  end

  def total_expected_expenses
    expenses.expected.sum(:amount)
  end

  # What is still left in all buckets after confirmed spending.
  def left_to_spend
    total_allocated - total_spent
  end

  # Expected income not yet assigned to any bucket (negative = over-allocated).
  def unallocated
    expected_income - total_allocated
  end

  private

  def starts_on_first_day_of_month
    errors.add(:starts_on, "must be the first day of a month") if starts_on && starts_on.day != 1
  end
end
