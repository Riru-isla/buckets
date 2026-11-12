# A monthly budget envelope, e.g. "Savings 1000", "Fixed expenses 1000", "Day to day 1000".
# `monthly_amount` is the default; each month gets its own BucketAllocation snapshot.
class Bucket < ApplicationRecord
  include Archivable

  MAX_AMOUNT = Archivable::MAX_AMOUNT
  # Named colors; the frontend maps each to a light and a dark shade. No red:
  # red is reserved for "over budget".
  COLORS = %w[teal blue violet amber green pink orange slate].freeze

  has_many :bucket_allocations, dependent: :restrict_with_error
  has_many :expenses, dependent: :restrict_with_error
  has_many :recurring_expenses, dependent: :restrict_with_error

  enum :kind, { spending: 0, savings: 1 }, validate: true

  validates :monthly_amount, numericality: { greater_than_or_equal_to: 0, less_than: MAX_AMOUNT }
  validates :color, inclusion: { in: COLORS }
  validate :receipts_need_spending, if: :for_receipts?

  before_validation :assign_color, on: :create
  before_save :take_over_receipts, if: -> { for_receipts? && will_save_change_to_for_receipts? }
  after_create :allocate_in_current_month

  # Buckets are never hard-deleted so past months keep their history.
  # Archiving removes the bucket from the current open month and stops its
  # recurring expenses. Not allowed while this month has expenses in it.
  def archive!
    month = household.current_month!
    if month.expenses.exists?(bucket: self)
      errors.add(:base, "This bucket has expenses this month. Move or delete them first.")
      raise ActiveRecord::RecordInvalid, self
    end

    transaction do
      update!(archived_at: Time.current, for_receipts: false)
      month.bucket_allocations.where(bucket: self).destroy_all
      recurring_expenses.active.find_each(&:stop!)
    end
  end

  # Updates the default amount; optionally also this month's allocation.
  def update_with_current_month!(attributes, apply_to_current_month: true)
    transaction do
      update!(attributes)
      if apply_to_current_month && saved_change_to_monthly_amount?
        # Anything carried over from last month stays on top of the new amount.
        allocation = current_allocation
        allocation.update!(amount: [ monthly_amount + allocation.carried_over, 0 ].max)
      end
    end
  end

  # Active buckets always have an allocation in the open month.
  def current_allocation
    household.current_month!.bucket_allocations.find_by!(bucket: self)
  end

  private

  # Receipts are day-to-day spending, never savings.
  def receipts_need_spending
    errors.add(:for_receipts, "must be a spending bucket") unless spending?
  end

  # Only one bucket receives new receipts: choosing this one unsets the other.
  def take_over_receipts
    household.buckets.where(for_receipts: true).where.not(id: id).update_all(for_receipts: false)
  end

  # The first color no active bucket uses yet, cycling once all are taken.
  def assign_color
    return if color.present? || household.nil?

    used = household.buckets.active.pluck(:color)
    self.color = (COLORS - used).first || COLORS[used.size % COLORS.size]
  end

  def allocate_in_current_month
    # find_or_create: opening a month (legacy households) already snapshots this bucket.
    household.current_month!.bucket_allocations.find_or_create_by!(bucket: self) { |a| a.amount = monthly_amount }
  end
end
