# A payment towards a purchase that doesn't come from a bucket. Payments from
# a bucket are expenses linked to the purchase instead.
class PurchasePayment < ApplicationRecord
  DEFAULT_DESCRIPTIONS = {
    "savings" => "Paid from savings",
    "before_tracking" => "Paid before using Buckets",
    "other" => "Payment"
  }.freeze

  belongs_to :purchase
  belongs_to :savings_movement, optional: true

  enum :source, { savings: 0, before_tracking: 1, other: 2 }, validate: true

  normalizes :description, with: ->(text) { text.squish }

  validates :amount, numericality: { greater_than: 0, less_than: Archivable::MAX_AMOUNT }
  validates :paid_on, presence: true
  validates :description, presence: true, length: { maximum: 100 }

  # Records the payment, adds it to the purchase and, when it comes from
  # savings, takes it out of the savings fund (from savings_goal when given,
  # otherwise from free savings). All or nothing.
  def self.record!(purchase:, amount:, source:, paid_on: Date.current, description: nil, created_by: nil, savings_goal: nil)
    payment = purchase.purchase_payments.new(
      amount: amount, source: source, paid_on: paid_on,
      description: description.presence || DEFAULT_DESCRIPTIONS[source.to_s] || "Payment"
    )
    payment.validate!

    transaction do
      purchase.lock!
      if payment.amount > purchase.remaining
        payment.errors.add(:amount, "is more than what's left to pay (#{Money.format(purchase.remaining)})")
        raise ActiveRecord::RecordInvalid, payment
      end
      if payment.savings?
        payment.savings_movement = SavingsMovement.record!(
          household: purchase.household, kind: :purchase_payment, amount: -payment.amount,
          description: "#{purchase.name}: #{payment.description}", occurred_on: payment.paid_on, created_by: created_by,
          savings_goal: savings_goal
        )
      end
      payment.save!
      purchase.update!(paid_amount: purchase.paid_amount + payment.amount)
      purchase.complete_if_paid!
    end
    payment
  end
end
