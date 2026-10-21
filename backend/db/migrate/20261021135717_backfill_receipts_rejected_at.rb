class BackfillReceiptsRejectedAt < ActiveRecord::Migration[8.1]
  # Receipts rejected before rejected_at existed: they were rejected when last updated.
  def up
    execute "UPDATE receipts SET rejected_at = updated_at WHERE status = 3 AND rejected_at IS NULL"
  end

  def down
    # Nothing to undo: the dates stay correct.
  end
end
