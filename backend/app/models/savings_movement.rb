# One entry in the savings fund's history: money in (+) or out (-).
#
# The fund's balance is stored on the household (savings_balance) and only
# changes through SavingsMovement.record!, which updates both together. Rows
# are append-only: a mistake is corrected with an opposite movement, so the
# history always explains the balance.
class SavingsMovement < ApplicationRecord
  class InsufficientFunds < StandardError; end

  belongs_to :household
  belongs_to :month, optional: true
  belongs_to :bucket, optional: true
  belongs_to :created_by, class_name: "User", optional: true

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

  scope :newest_first, -> { order(occurred_on: :desc, id: :desc) }

  def readonly?
    persisted? || super
  end

  # Records a movement and updates the household's balance in one go.
  # Raises InsufficientFunds when it would take the fund below zero.
  def self.record!(household:, amount:, kind:, description:, occurred_on: Date.current, **links)
    movement = new(household: household, amount: amount, kind: kind, description: description,
                   occurred_on: occurred_on, balance_after: 0, **links)
    movement.validate!

    transaction do
      household.lock! # reloads the row and holds it until the transaction ends
      balance = household.savings_balance + movement.amount
      if balance.negative?
        raise InsufficientFunds,
              "Your savings fund has #{Money.format(household.savings_balance)}, not enough for #{Money.format(-movement.amount)}"
      end

      household.update!(savings_balance: balance)
      movement.balance_after = balance
      movement.save!
    end
    movement
  end
end
