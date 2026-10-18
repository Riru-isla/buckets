class CreateSavingsGoals < ActiveRecord::Migration[8.1]
  def change
    create_table :savings_goals do |t|
      t.references :household, null: false, foreign_key: true
      t.string :name, null: false
      # Money from the savings fund set aside for this goal (it stays in the fund).
      t.decimal :amount, precision: 12, scale: 2, null: false, default: 0
      # Optional: how much the goal needs, to show progress.
      t.decimal :target_amount, precision: 12, scale: 2
      t.integer :position, null: false, default: 0
      t.datetime :archived_at
      t.timestamps

      t.check_constraint "amount >= 0", name: "savings_goals_amount_non_negative"
      t.check_constraint "target_amount IS NULL OR target_amount > 0", name: "savings_goals_target_positive"
    end

    # Which goal a movement paid from or added to (none = free savings).
    add_reference :savings_movements, :savings_goal, foreign_key: true
  end
end
