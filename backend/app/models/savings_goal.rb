# Part of the savings fund set aside for something ("BMW", "e-drum kit").
#
# The money stays in the fund: setting it aside or releasing it doesn't change
# the balance, only how much of it is free. Goals never add up to more than
# the balance. Money leaves a goal when a movement pays from it (see
# SavingsMovement.record!). Archived goals have released their money and stay
# for the history of the movements that used them.
class SavingsGoal < ApplicationRecord
  include Archivable

  has_many :savings_movements, dependent: :restrict_with_error

  validates :amount, numericality: { greater_than_or_equal_to: 0, less_than: Archivable::MAX_AMOUNT }
  validates :target_amount, numericality: { greater_than: 0, less_than: Archivable::MAX_AMOUNT }, allow_nil: true

  # Saves the goal (new or changed) with `amount` set aside, as long as the
  # household's free savings cover the difference.
  def save_setting_aside!
    validate!
    transaction do
      household.lock!
      others = household.savings_goals.active.where.not(id: id).sum(:amount)
      available = household.savings_balance - others
      if amount > available
        raise SavingsMovement::InsufficientFunds,
              "You can set aside up to #{Money.format(available)} for this goal: that's what is free in your savings"
      end

      save!
    end
    self
  end

  # Archives the goal, releasing its money to free savings.
  def archive!
    update!(amount: 0, archived_at: Time.current)
  end

  def remaining
    target_amount && [ target_amount - amount, 0 ].max
  end
end
