class CreateIncomeEntries < ActiveRecord::Migration[8.1]
  def change
    create_table :income_entries do |t|
      t.references :month, null: false, foreign_key: true
      t.references :income_source, null: false, foreign_key: true
      t.decimal :expected_amount, precision: 12, scale: 2, null: false, default: 0
      t.decimal :real_amount, precision: 12, scale: 2 # nil until the money arrives

      t.timestamps
    end
    add_index :income_entries, %i[month_id income_source_id], unique: true
    add_check_constraint :income_entries, "expected_amount >= 0", name: "income_entries_expected_amount_non_negative"
    add_check_constraint :income_entries, "real_amount >= 0", name: "income_entries_real_amount_non_negative"
  end
end
