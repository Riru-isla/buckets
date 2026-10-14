# A monthly budget envelope, e.g. "Savings 1000", "Fixed expenses 1000", "Day to day 1000".
# `monthly_amount` is the default; each month gets its own BucketAllocation snapshot.
class Bucket < ApplicationRecord
  MAX_AMOUNT = 10_000_000_000 # decimal(12,2)

  belongs_to :household
  has_many :bucket_allocations, dependent: :restrict_with_error

  enum :kind, { spending: 0, savings: 1 }, validate: true

  scope :active, -> { where(archived_at: nil) }
  scope :ordered, -> { order(:position, :id) }

  validates :name, presence: true, length: { maximum: 50 }
  validates :name, uniqueness: { scope: :household_id, case_sensitive: false, conditions: -> { active } },
                   unless: :archived?
  validates :monthly_amount, numericality: { greater_than_or_equal_to: 0, less_than: MAX_AMOUNT }

  normalizes :name, with: ->(name) { name.squish }

  before_create :append_to_end
  after_create :allocate_in_current_month

  def archived?
    archived_at.present?
  end

  # Buckets are never hard-deleted so past months keep their history.
  # Archiving removes the bucket from the current open month only.
  def archive!
    transaction do
      update!(archived_at: Time.current)
      household.current_month!.bucket_allocations.where(bucket: self).destroy_all
    end
  end

  # Updates the default amount; optionally also this month's allocation.
  def update_with_current_month!(attributes, apply_to_current_month: true)
    transaction do
      update!(attributes)
      if apply_to_current_month && saved_change_to_monthly_amount?
        current_allocation.update!(amount: monthly_amount)
      end
    end
  end

  # Active buckets always have an allocation in the open month.
  def current_allocation
    household.current_month!.bucket_allocations.find_by!(bucket: self)
  end

  private

  def append_to_end
    self.position = (household.buckets.maximum(:position) || -1) + 1 if position.zero?
  end

  def allocate_in_current_month
    # find_or_create: opening a month (legacy households) already snapshots this bucket.
    household.current_month!.bucket_allocations.find_or_create_by!(bucket: self) { |a| a.amount = monthly_amount }
  end
end
