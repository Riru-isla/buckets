# Gives households created before categories existed the default set.
class SeedDefaultCategories < ActiveRecord::Migration[8.1]
  DEFAULTS = [ "Groceries", "Housing", "Utilities", "Transport", "Health", "Subscriptions",
               "Dining out", "Leisure", "Hobbies", "Shopping", "Other" ].freeze

  def up
    now = connection.quote(Time.current)
    DEFAULTS.each_with_index do |name, position|
      execute <<~SQL
        INSERT INTO categories (household_id, name, position, created_at, updated_at)
        SELECT h.id, #{connection.quote(name)}, #{position}, #{now}, #{now}
        FROM households h
        WHERE NOT EXISTS (SELECT 1 FROM categories c WHERE c.household_id = h.id)
           OR EXISTS (SELECT 1 FROM categories c WHERE c.household_id = h.id AND c.created_at = #{now})
      SQL
    end
  end

  def down
    # Data-only migration; categories are left in place.
  end
end
