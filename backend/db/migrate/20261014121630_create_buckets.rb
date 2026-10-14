class CreateBuckets < ActiveRecord::Migration[8.1]
  def change
    create_table :buckets do |t|
      t.references :household, null: false, foreign_key: true
      t.string :name, null: false
      t.integer :kind, null: false, default: 0
      t.decimal :monthly_amount, precision: 12, scale: 2, null: false, default: 0
      t.integer :position, null: false, default: 0
      t.datetime :archived_at

      t.timestamps
    end
    add_index :buckets, "household_id, lower(name)", unique: true, where: "archived_at IS NULL",
                                                     name: "index_buckets_unique_active_name"
    add_check_constraint :buckets, "monthly_amount >= 0", name: "buckets_monthly_amount_non_negative"
  end
end
