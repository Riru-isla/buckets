class AddRejectedAtToReceipts < ActiveRecord::Migration[8.1]
  def change
    add_column :receipts, :rejected_at, :datetime
  end
end
