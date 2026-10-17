class AddSavingsBalanceToHouseholds < ActiveRecord::Migration[8.1]
  def change
    add_column :households, :savings_balance, :decimal, precision: 12, scale: 2, null: false, default: 0
    add_check_constraint :households, "savings_balance >= 0", name: "households_savings_balance_non_negative"
  end
end
