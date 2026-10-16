# Free-form labels ("warhammer", "gift"); an expense can have many.
class Tag < ApplicationRecord
  MAX_LENGTH = 30
  MAX_PER_EXPENSE = 10

  belongs_to :household
  has_many :expense_tags, dependent: :restrict_with_error
  has_many :expenses, through: :expense_tags

  normalizes :name, with: ->(name) { normalize(name) }

  validates :name, presence: true, length: { maximum: MAX_LENGTH }, uniqueness: { scope: :household_id }

  def self.normalize(name)
    name.to_s.squish.downcase.delete_prefix("#")
  end

  # "Warhammer, #gift ,warhammer" or ["Warhammer", "gift"] -> ["warhammer", "gift"]
  def self.normalize_list(names)
    list = names.is_a?(String) ? names.split(",") : Array(names)
    list.map { normalize(it) }.reject(&:blank?).uniq
  end
end
