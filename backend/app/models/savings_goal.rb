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
      ensure_free_savings_cover!
      save!
    end
    self
  end

  # Moves money between free savings and this goal: positive adds to the goal,
  # negative takes it back out to free savings. The fund balance doesn't change.
  def move!(change)
    change = BigDecimal(change.to_s)
    transaction do
      household.lock! # goals only change under it, so the reload below is current
      reload
      if -change > amount
        raise SavingsMovement::InsufficientFunds,
              "#{name} has #{Money.format(amount)}: you can take out up to that"
      end

      self.amount = amount + change
      ensure_free_savings_cover!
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

  private

  def ensure_free_savings_cover!
    others = household.savings_goals.active.where.not(id: id).sum(:amount)
    available = household.savings_balance - others
    return if amount <= available

    free = available - (amount_in_database || 0)
    raise SavingsMovement::InsufficientFunds,
          "Your free savings are #{Money.format(free)}: you can add up to that to #{name.presence || 'this goal'}"
  end
end
