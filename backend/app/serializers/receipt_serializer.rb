module ReceiptSerializer
  def self.call(receipt)
    {
      id: receipt.id,
      status: receipt.status,
      # Expense form values the model read (description, amount, spent_on, bucket_id...), or nil.
      proposal: receipt.proposal,
      provider: receipt.provider,
      model: receipt.model,
      error: receipt.error,
      expense_id: receipt.expense_id,
      # Rejected receipts are deleted for good on this day (can be undone until then).
      deleted_on: receipt.deleted_on&.iso8601,
      created_at: receipt.created_at.iso8601
    }
  end
end
