class CreateBucketAllocations < ActiveRecord::Migration[8.1]
  def change
    create_table :bucket_allocations do |t|
      t.references :month, null: false, foreign_key: true
      t.references :bucket, null: false, foreign_key: true
      t.decimal :amount, precision: 12, scale: 2, null: false, default: 0

      t.timestamps
    end
    add_index :bucket_allocations, %i[month_id bucket_id], unique: true
    add_check_constraint :bucket_allocations, "amount >= 0", name: "bucket_allocations_amount_non_negative"
  end
end
