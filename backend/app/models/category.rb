# What an expense was for ("Groceries", "Hobbies"); one per expense, used for analytics.
class Category < ApplicationRecord
  include Archivable

  DEFAULTS = [ "Groceries", "Housing", "Utilities", "Transport", "Health", "Subscriptions",
               "Dining out", "Leisure", "Hobbies", "Shopping", "Other" ].freeze

  has_many :expenses, dependent: :restrict_with_error

  def self.create_defaults_for!(household)
    DEFAULTS.each_with_index { |name, position| household.categories.create!(name: name, position: position + 1) }
  end

  # Hidden from pickers; existing expenses keep it.
  def archive!
    update!(archived_at: Time.current)
  end
end
