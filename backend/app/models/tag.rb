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

  # Renames the tag on every expense and repeating expense. Renaming to the
  # name of another tag merges the two. Returns the tag that remains.
  def rename!(new_name)
    target = household.tags.where.not(id: id).find_by(name: Tag.normalize(new_name))
    transaction do
      next merge_into!(target) if target

      old_name = name
      update!(name: new_name)
      replace_in_recurring!(old_name, name)
      self
    end
  end

  # Removes the tag from every expense and repeating expense (the expenses
  # stay), then deletes it.
  def remove_everywhere!
    transaction do
      # A plain delete; on the association delete_all would try to nullify.
      ExpenseTag.where(tag_id: id).delete_all
      replace_in_recurring!(name, nil)
      destroy!
    end
  end

  private

  def merge_into!(target)
    expense_tags.where(expense_id: target.expense_tags.select(:expense_id)).delete_all
    expense_tags.update_all(tag_id: target.id)
    replace_in_recurring!(name, target.name)
    destroy!
    target
  end

  # Repeating expenses keep tag names (copied to each month), so rename or
  # drop the name there too.
  def replace_in_recurring!(from, to)
    household.recurring_expenses.where("? = ANY(tag_names)", from).find_each do |recurring|
      recurring.update_columns(tag_names: recurring.tag_names.map { it == from ? to : it }.compact.uniq)
    end
  end
end
