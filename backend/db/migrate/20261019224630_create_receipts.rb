class CreateReceipts < ActiveRecord::Migration[8.1]
  def change
    # A photo of a receipt, read by an AI model into a proposed expense that the
    # user reviews: accepting it creates the expense (nothing is created before).
    create_table :receipts do |t|
      t.references :household, null: false, foreign_key: true
      t.references :created_by, foreign_key: { to_table: :users }
      t.integer :status, null: false, default: 0
      # What the model read, as expense form values (merchant, amount, date, bucket...).
      t.jsonb :proposal
      t.string :provider
      t.string :model
      t.string :error
      t.references :expense, foreign_key: true
      t.timestamps

      t.index %i[household_id status]
    end
  end
end
