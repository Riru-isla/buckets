# Something big being paid for: outright from savings, or in parts (upfront +
# monthly payments). No interest: the total is what will leave your account.
class CreatePurchases < ActiveRecord::Migration[8.1]
  def change
    create_table :purchases do |t|
      t.references :household, null: false, foreign_key: true
      t.references :category, null: false, foreign_key: true
      t.string :name, null: false
      t.decimal :total_amount, precision: 12, scale: 2, null: false
      # Paid outside buckets (upfront, extra) plus bucket payments of closed
      # months. The open month's paid payments are added on top when shown.
      t.decimal :paid_amount, precision: 12, scale: 2, null: false, default: 0
      t.decimal :monthly_amount, precision: 12, scale: 2
      t.references :bucket, foreign_key: true # the bucket the monthly payment comes from
      t.date :started_on, null: false
      t.datetime :completed_at
      t.text :note

      t.timestamps
    end
    add_check_constraint :purchases, "total_amount > 0", name: "purchases_total_positive"
    add_check_constraint :purchases, "paid_amount >= 0", name: "purchases_paid_non_negative"
    add_check_constraint :purchases, "monthly_amount IS NULL OR monthly_amount > 0", name: "purchases_monthly_positive"
  end
end
