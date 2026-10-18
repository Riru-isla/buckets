# One entry in the savings fund's history: money in (+) or out (-).
#
# The fund's balance is stored on the household (savings_balance) and only
# changes through SavingsMovement.record!, which updates both together. Rows
# are append-only: a mistake is corrected with an opposite movement, so the
# history always explains the balance.
#
# Part of the fund can be set aside in goals. A movement with a goal adds to or
# pays from that goal; without one, money out comes from free savings only, so
# a goal is never spent without choosing it.
class SavingsMovement < ApplicationRecord
  class InsufficientFunds < StandardError; end

  belongs_to :household
  belongs_to :month, optional: true
  belongs_to :bucket, optional: true
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :savings_goal, optional: true

  enum :kind, {
    month_leftover: 0,      # a bucket's leftover sent to savings at month close
    overspending_cover: 1,  # a bucket's overspending covered from savings at month close
    deposit: 2,             # added by hand
    withdrawal: 3,          # taken out by hand
    purchase_payment: 4     # paid towards a purchase
  }, validate: true

  normalizes :description, with: ->(text) { text.squish }

  validates :description, presence: true, length: { maximum: 100 }
  validates :amount, numericality: { other_than: 0, greater_than: -Archivable::MAX_AMOUNT, less_than: Archivable::MAX_AMOUNT }
  validates :occurred_on, presence: true
  validate :goal_of_the_household

  scope :newest_first, -> { order(occurred_on: :desc, id: :desc) }

  def readonly?
    persisted? || super
  end

  # Records a movement and updates the household's balance (and the goal's
  # money, with savings_goal:) in one go. Raises InsufficientFunds when the
  # goal, or the free savings without one, can't pay for it.
  def self.record!(household:, amount:, kind:, description:, occurred_on: Date.current, **links)
    movement = new(household: household, amount: amount, kind: kind, description: description,
                   occurred_on: occurred_on, balance_after: 0, **links)
    movement.validate!

    transaction do
      household.lock! # reloads the row and holds it until the transaction ends; goals change under it too
      movement.goal_has_enough!
      goal = movement.savings_goal&.reload
      goal&.update!(amount: goal.amount + movement.amount)
      balance = household.savings_balance + movement.amount
      household.update!(savings_balance: balance)
      movement.balance_after = balance
      movement.save!
    end
    movement
  end

  def goal_has_enough!
    return unless amount.negative?

    needed = Money.format(-amount)
    if savings_goal
      goal = savings_goal.reload
      raise InsufficientFunds, "#{goal.name} has #{Money.format(goal.amount)}, not enough for #{needed}" if goal.amount < -amount
    else
      free = household.free_savings
      return if free >= -amount

      set_aside = household.savings_balance - free
      raise InsufficientFunds, "Your savings fund has #{Money.format(household.savings_balance)}, not enough for #{needed}" if set_aside.zero?

      raise InsufficientFunds, "Your free savings are #{Money.format(free)} (#{Money.format(set_aside)} is set aside for goals), " \
                               "not enough for #{needed}. Pay from a goal or release some of its money first"
    end
  end

  private

  def goal_of_the_household
    return unless savings_goal && (savings_goal.household_id != household_id || savings_goal.archived?)

    errors.add(:savings_goal, "must be an active goal of this household")
  end
end
