# A source's income for one month: what was expected and what really arrived.
class IncomeEntry < ApplicationRecord
  belongs_to :month
  belongs_to :income_source

  validates :income_source_id, uniqueness: { scope: :month_id }
  validates :expected_amount, numericality: { greater_than_or_equal_to: 0, less_than: Archivable::MAX_AMOUNT }
  validates :real_amount, numericality: { greater_than_or_equal_to: 0, less_than: Archivable::MAX_AMOUNT },
                          allow_nil: true
  validate :same_household
  validate :month_is_open, on: :update

  def received?
    !real_amount.nil?
  end

  # real - expected; nil until the money arrives.
  def difference
    real_amount - expected_amount if received?
  end

  private

  def same_household
    return unless month && income_source

    if month.household_id != income_source.household_id
      errors.add(:income_source, "must belong to the same household as the month")
    end
  end

  def month_is_open
    errors.add(:month, "is closed and can no longer be changed") if month&.closed?
  end
end
