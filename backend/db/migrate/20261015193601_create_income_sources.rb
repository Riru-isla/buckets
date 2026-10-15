class CreateIncomeSources < ActiveRecord::Migration[8.1]
  def change
    create_table :income_sources do |t|
      t.references :household, null: false, foreign_key: true
      t.string :name, null: false
      t.decimal :expected_amount, precision: 12, scale: 2, null: false, default: 0
      t.integer :position, null: false, default: 0
      t.datetime :archived_at

      t.timestamps
    end
    add_index :income_sources, "household_id, lower(name)", unique: true, where: "archived_at IS NULL",
                                                            name: "index_income_sources_unique_active_name"
    add_check_constraint :income_sources, "expected_amount >= 0", name: "income_sources_expected_amount_non_negative"
  end
end
