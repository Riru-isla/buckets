# Payments towards a purchase that don't come from a bucket: the upfront
# payment, extra payments, or what was paid before using the app. Bucket
# payments are expenses linked to the purchase.
class CreatePurchasePayments < ActiveRecord::Migration[8.1]
  def change
    create_table :purchase_payments do |t|
      t.references :purchase, null: false, foreign_key: true
      t.integer :source, null: false
      t.decimal :amount, precision: 12, scale: 2, null: false
      t.date :paid_on, null: false
      t.string :description, null: false
      t.references :savings_movement, foreign_key: true

      t.timestamps
    end
    add_check_constraint :purchase_payments, "amount > 0", name: "purchase_payments_amount_positive"
  end
end
