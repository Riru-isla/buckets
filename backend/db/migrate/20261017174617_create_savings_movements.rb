# Append-only history of the savings fund. The balance itself is stored on the
# household and updated together with each movement.
class CreateSavingsMovements < ActiveRecord::Migration[8.1]
  def change
    create_table :savings_movements do |t|
      t.references :household, null: false, foreign_key: true
      t.integer :kind, null: false
      t.decimal :amount, precision: 12, scale: 2, null: false # + into the fund, - out of it
      t.decimal :balance_after, precision: 12, scale: 2, null: false
      t.string :description, null: false
      t.date :occurred_on, null: false
      t.references :month, foreign_key: true   # month-close movements
      t.references :bucket, foreign_key: true  # which bucket's leftover
      t.references :created_by, foreign_key: { to_table: :users }

      t.timestamps
    end
    add_index :savings_movements, %i[household_id occurred_on id]
    add_check_constraint :savings_movements, "amount <> 0", name: "savings_movements_amount_not_zero"
  end
end
