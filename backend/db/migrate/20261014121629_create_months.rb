class CreateMonths < ActiveRecord::Migration[8.1]
  def change
    create_table :months do |t|
      t.references :household, null: false, foreign_key: true
      t.date :starts_on, null: false # always the 1st of the month
      t.integer :status, null: false, default: 0
      t.datetime :closed_at

      t.timestamps
    end
    add_index :months, %i[household_id starts_on], unique: true
    # A household can only have one open month at a time.
    add_index :months, :household_id, unique: true, where: "status = 0", name: "index_months_one_open_per_household"
    add_check_constraint :months, "EXTRACT(DAY FROM starts_on) = 1", name: "months_starts_on_first_day"
  end
end
