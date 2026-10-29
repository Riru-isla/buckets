# Something big being paid for: the e-drum kit, a phone, the bike. Paid
# outright, or in parts: an upfront payment plus monthly payments that are
# expenses in a bucket. No interest: the total is what leaves your account.
#
# paid_amount is stored: payments outside buckets (PurchasePayment) are added
# right away, bucket payments when their month closes. The open month's paid
# bucket payments are added on top when showing it (see #paid_total).
class Purchase < ApplicationRecord
  include HouseholdScopedReferences

  belongs_to :household
  belongs_to :category
  belongs_to :bucket, optional: true
  has_many :purchase_payments, dependent: :delete_all
  has_many :expenses, dependent: :restrict_with_error
  has_many :recurring_expenses, dependent: :restrict_with_error

  normalizes :name, with: ->(text) { text.squish }

  validates :name, presence: true, length: { maximum: 100 }
  validates :total_amount, numericality: { greater_than: 0, less_than: Archivable::MAX_AMOUNT }
  validates :monthly_amount, numericality: { greater_than: 0, less_than: Archivable::MAX_AMOUNT }, allow_nil: true
  validates :started_on, presence: true
  validates :note, length: { maximum: 500 }
  # Free text (e.g. the real price, what the loan costs); empty means no note.
  normalizes :note, with: ->(note) { note.strip.presence }
  validates :bucket, presence: { message: "must be chosen for the monthly payment" }, if: :monthly_amount
  validates_same_household :category, :bucket

  scope :active, -> { where(completed_at: nil) }
  scope :completed, -> { where.not(completed_at: nil) }

  def completed?
    completed_at.present?
  end

  # Paid bucket payments of the open month, not yet in paid_amount.
  def paid_this_month
    month = household.current_month
    month ? month.expenses.confirmed.where(purchase_id: id).sum(:amount) : 0
  end

  def paid_total(this_month = paid_this_month)
    paid_amount + this_month
  end

  def remaining(this_month = paid_this_month)
    [ total_amount - paid_total(this_month), 0 ].max
  end

  # The active monthly payment, if any.
  def monthly_payment
    recurring_expenses.active.first
  end

  # Saves changes and keeps the monthly payment (a recurring expense in the
  # chosen bucket) in line: created, updated, or stopped when the monthly
  # amount is cleared. Changes apply from the next month's expected payment.
  def update_plan!(attributes = {})
    transaction do
      update!(attributes)
      recurring = monthly_payment
      if monthly_amount && !completed?
        details = { bucket: bucket, category: category, description: "#{name} payment", amount: monthly_amount }
        recurring ? recurring.update!(details) : household.recurring_expenses.create!(details.merge(purchase: self))
      elsif recurring
        recurring.stop!
      end
    end
  end

  # How many monthly payments are left, optionally after an extra payment now.
  # nil without a monthly payment.
  def payments_left(extra: 0)
    left = remaining - extra
    return 0 unless left.positive?
    return unless monthly_amount

    (left / monthly_amount).ceil
  end

  # The month of the last monthly payment (first day), optionally after an
  # extra payment now. Counting starts this month when its payment is still
  # expected, otherwise next month.
  def last_payment_month(extra: 0)
    count = payments_left(extra: extra)
    return if count.nil? || count.zero?

    month = household.current_month
    pending = month && month.expenses.expected.exists?(purchase_id: id)
    first = pending ? month.starts_on : (month&.starts_on || Date.current.beginning_of_month).next_month
    first >> (count - 1)
  end

  # Marks the purchase as paid off once nothing is left: the monthly payment
  # stops and unpaid expected payments of the open month are removed.
  def complete_if_paid!
    return if completed? || remaining.positive?

    update!(completed_at: Time.current)
    recurring_expenses.active.find_each(&:stop!)
    household.current_month&.expenses&.expected&.where(purchase_id: id)&.destroy_all
  end
end
