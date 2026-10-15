# Where money comes from, e.g. "Main job" or "Freelance". `expected_amount` is the
# default; each month gets its own IncomeEntry with the expected and real amount.
class IncomeSource < ApplicationRecord
  include Archivable

  has_many :income_entries, dependent: :restrict_with_error

  validates :expected_amount, numericality: { greater_than_or_equal_to: 0, less_than: Archivable::MAX_AMOUNT }

  after_create :add_to_current_month

  # Removes the source from the current month, unless money was already
  # recorded there (that real income must stay in the month's totals).
  def archive!
    transaction do
      update!(archived_at: Time.current)
      household.current_month!.income_entries.where(income_source: self, real_amount: nil).destroy_all
    end
  end

  # Updates the default expected amount; optionally also this month's entry.
  def update_with_current_month!(attributes, apply_to_current_month: true)
    transaction do
      update!(attributes)
      if apply_to_current_month && saved_change_to_expected_amount?
        current_entry.update!(expected_amount: expected_amount)
      end
    end
  end

  # Active sources always have an entry in the open month.
  def current_entry
    household.current_month!.income_entries.find_by!(income_source: self)
  end

  private

  def add_to_current_month
    household.current_month!.income_entries.find_or_create_by!(income_source: self) do |entry|
      entry.expected_amount = expected_amount
    end
  end
end
