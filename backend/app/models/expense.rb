# Money spent from a bucket. `expected` expenses (e.g. this month's copy of a
# recurring one) are planned but not paid yet; `confirmed` ones really happened.
class Expense < ApplicationRecord
  include HouseholdScopedReferences
  include Taggable

  belongs_to :household
  belongs_to :month
  belongs_to :bucket
  belongs_to :category
  belongs_to :recurring_expense, optional: true
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :purchase, optional: true
  # The receipt photo it came from, deleted with it.
  has_one :receipt, dependent: :destroy

  enum :status, { expected: 0, confirmed: 1 }, validate: true

  normalizes :description, with: ->(text) { text.squish }

  validates :description, presence: true, length: { maximum: 100 }
  validates :amount, numericality: { greater_than: 0, less_than: Archivable::MAX_AMOUNT }
  validates :spent_on, presence: true, if: :confirmed?
  validates :note, length: { maximum: 500 }
  validates_same_household :month, :bucket, :category, :purchase
  validate :purchase_not_paid_off, if: -> { purchase && will_save_change_to_purchase_id? }
  validate :month_is_open
  validate :bucket_is_active, if: -> { new_record? || will_save_change_to_bucket_id? }

  before_destroy :ensure_month_open

  scope :newest_first, -> { order(Arel.sql("spent_on DESC NULLS FIRST"), id: :desc) }

  # Marks an expected expense as paid, optionally with the real amount/date.
  def confirm!(amount: nil, spent_on: nil)
    self.amount = amount if amount.present?
    update!(status: :confirmed, spent_on: spent_on.presence || self.spent_on || Date.current)
  end

  def repeats_monthly?
    recurring_expense&.active? || false
  end

  # Turns monthly repetition on (from this expense) or off (future months stop
  # expecting it). Past and current expenses are left as they are.
  def update_repeating!(repeats)
    if repeats && !repeats_monthly?
      recurring = household.recurring_expenses.create!(
        bucket: bucket, category: category, description: description, amount: amount, tag_names: tag_names
      )
      update!(recurring_expense: recurring)
    elsif !repeats && repeats_monthly?
      recurring_expense.stop!
    end
  end

  # The most recent expense with the same description, used to pre-fill the
  # bucket, category and tags when the user types "Mercadona" again.
  def self.last_like(description)
    where("lower(description) = ?", description.to_s.squish.downcase).order(created_at: :desc, id: :desc).first
  end

  private

  def month_is_open
    errors.add(:month, "is closed and can no longer be changed") if month&.closed?
  end

  def purchase_not_paid_off
    errors.add(:purchase, "is already paid off") if purchase.completed?
  end

  def bucket_is_active
    errors.add(:bucket, "has been removed") if bucket&.archived?
  end

  def ensure_month_open
    return unless month.closed?

    errors.add(:month, "is closed and can no longer be changed")
    throw :abort
  end
end
