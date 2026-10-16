class CreateExpenses < ActiveRecord::Migration[8.1]
  def change
    create_table :expenses do |t|
      t.references :household, null: false, foreign_key: true
      t.references :month, null: false, foreign_key: true
      t.references :bucket, null: false, foreign_key: true
      t.references :category, null: false, foreign_key: true
      t.references :recurring_expense, foreign_key: true
      t.references :created_by, foreign_key: { to_table: :users }
      t.string :description, null: false
      t.decimal :amount, precision: 12, scale: 2, null: false
      t.integer :status, null: false, default: 1
      t.date :spent_on # nil while expected
      t.text :note

      t.timestamps
    end
    add_index :expenses, %i[month_id bucket_id status]
    add_index :expenses, "household_id, lower(description)", name: "index_expenses_on_household_description"
    add_check_constraint :expenses, "amount > 0", name: "expenses_amount_positive"
    add_check_constraint :expenses, "status = 0 OR spent_on IS NOT NULL", name: "expenses_confirmed_have_date"
  end
end
