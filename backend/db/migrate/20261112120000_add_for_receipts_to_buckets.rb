class AddForReceiptsToBuckets < ActiveRecord::Migration[8.1]
  # The bucket new receipts go to (at most one active per household). Starts on
  # each household's "Day to day" bucket, when it has one.
  def up
    add_column :buckets, :for_receipts, :boolean, default: false, null: false
    add_index :buckets, :household_id, unique: true, where: "for_receipts AND archived_at IS NULL",
                                       name: "index_buckets_one_for_receipts"
    execute <<~SQL
      UPDATE buckets SET for_receipts = TRUE
      WHERE id IN (
        SELECT DISTINCT ON (household_id) id FROM buckets
        WHERE archived_at IS NULL AND kind = 0 AND name ~* 'day.?to.?day|d[ií]a a d[ií]a|diario'
        ORDER BY household_id, position, id
      )
    SQL
  end

  def down
    remove_index :buckets, name: "index_buckets_one_for_receipts"
    remove_column :buckets, :for_receipts
  end
end
