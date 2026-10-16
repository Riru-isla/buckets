# An expense that repeats every month ("Netflix 10"). Each new month gets an
# *expected* copy that the user confirms once it is actually paid.
class RecurringExpense < ApplicationRecord
  include HouseholdScopedReferences

  belongs_to :household
  belongs_to :bucket
  belongs_to :category
  has_many :expenses, dependent: :nullify

  scope :active, -> { where(archived_at: nil) }

  normalizes :description, with: ->(text) { text.squish }

  validates :description, presence: true, length: { maximum: 100 }
  validates :amount, numericality: { greater_than: 0, less_than: Archivable::MAX_AMOUNT }
  validates_same_household :bucket, :category
  validate :tag_names_within_limits

  def tag_names=(names)
    super(Tag.normalize_list(names))
  end

  def active?
    archived_at.nil?
  end

  # Stops future months from getting this expense; past expenses are kept.
  def stop!
    update!(archived_at: Time.current)
  end

  def expected_expense_for(month)
    month.expenses.build(
      household: household, recurring_expense: self, bucket: bucket, category: category,
      description: description, amount: amount, status: :expected, tag_names: tag_names
    )
  end

  private

  def tag_names_within_limits
    errors.add(:tag_names, "can have at most #{Tag::MAX_PER_EXPENSE} tags") if tag_names.size > Tag::MAX_PER_EXPENSE
  end
end
