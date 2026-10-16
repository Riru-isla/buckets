class AddLeftoverHandlingToBucketAllocations < ActiveRecord::Migration[8.1]
  def change
    change_table :bucket_allocations, bulk: true do |t|
      # Received from the previous month's leftovers (negative = overspending taken from it).
      # Already included in `amount`.
      t.decimal :carried_over, precision: 12, scale: 2, null: false, default: 0
      # What the user decided when this month was closed.
      t.decimal :leftover_amount, precision: 12, scale: 2
      t.string :leftover_action
      t.references :leftover_target_bucket, foreign_key: { to_table: :buckets }
    end
  end
end
