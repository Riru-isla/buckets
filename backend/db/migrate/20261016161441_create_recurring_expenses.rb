class CreateRecurringExpenses < ActiveRecord::Migration[8.1]
  def change
    create_table :recurring_expenses do |t|
      t.references :household, null: false, foreign_key: true
      t.references :bucket, null: false, foreign_key: true
      t.references :category, null: false, foreign_key: true
      t.string :description, null: false
      t.decimal :amount, precision: 12, scale: 2, null: false
      t.string :tag_names, array: true, null: false, default: []
      t.datetime :archived_at # stopped repeating

      t.timestamps
    end
    add_check_constraint :recurring_expenses, "amount > 0", name: "recurring_expenses_amount_positive"
  end
end
