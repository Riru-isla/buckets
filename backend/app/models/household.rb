class Household < ApplicationRecord
  INVITE_CODE_LENGTH = 8
  # No 0/O/1/I to keep codes easy to read out loud or type on a phone.
  INVITE_CODE_ALPHABET = ("A".."Z").to_a + ("2".."9").to_a - %w[O I]

  has_many :users, dependent: :restrict_with_error
  has_many :receipts, dependent: :destroy # before the expenses they point to; removes their photos
  # Expenses go first: buckets and categories refuse to be destroyed while used.
  # delete_all skips the closed-month guard (expense_tags cascade in the DB).
  has_many :expenses, dependent: :delete_all
  has_many :recurring_expenses, dependent: :destroy
  # Before savings movements: purchase payments point at them.
  has_many :purchases, dependent: :destroy
  has_many :savings_movements, dependent: :delete_all
  has_many :savings_goals, dependent: :delete_all # after the movements that reference them
  has_many :months, dependent: :destroy
  has_many :buckets, dependent: :destroy
  has_many :income_sources, dependent: :destroy
  has_many :categories, dependent: :destroy
  has_many :tags, dependent: :destroy

  validates :name, presence: true, length: { maximum: 100 }
  validates :invite_code, presence: true, uniqueness: true

  before_validation :assign_invite_code, on: :create
  after_create :create_default_categories, :open_first_month

  def self.normalize_invite_code(code)
    code.to_s.strip.upcase
  end

  def owner
    users.find_by(role: :owner)
  end

  # The active goal with this id (nil for a blank id; not found for others').
  def savings_goal_for(id)
    savings_goals.active.find(id) if id.present?
  end

  # Savings not set aside for any goal.
  def free_savings
    savings_balance - savings_goals.active.sum(:amount)
  end

  def current_month
    months.find_by(status: :open)
  end

  # Households always have an open month; this also covers data created before months existed.
  def current_month!
    current_month || Month.open_for!(self)
  end

  def regenerate_invite_code!
    self.invite_code = nil
    assign_invite_code
    save!
  end

  private

  def assign_invite_code
    return if invite_code.present?

    loop do
      self.invite_code = Array.new(INVITE_CODE_LENGTH) { INVITE_CODE_ALPHABET.sample(random: SecureRandom) }.join
      break unless Household.exists?(invite_code: invite_code)
    end
  end

  def create_default_categories
    Category.create_defaults_for!(self)
  end

  def open_first_month
    Month.open_for!(self)
  end
end
