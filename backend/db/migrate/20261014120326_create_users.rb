class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.references :household, null: false, foreign_key: true
      t.string :email, null: false
      t.string :password_digest, null: false
      t.string :display_name, null: false
      t.string :currency_symbol, null: false, default: "€"
      t.integer :role, null: false, default: 1

      t.timestamps
    end
    add_index :users, "lower(email)", unique: true, name: "index_users_on_lower_email"
  end
end
