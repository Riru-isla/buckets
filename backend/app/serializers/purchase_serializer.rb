module PurchaseSerializer
  # paid_this_month can be passed in (pre-computed for lists) to avoid a query per purchase.
  def self.call(purchase, paid_this_month: nil, include_payments: false)
    this_month = paid_this_month || purchase.paid_this_month
    remaining = purchase.remaining(this_month)
    data = {
      id: purchase.id,
      name: purchase.name,
      category_id: purchase.category_id,
      category_name: purchase.category.name,
      total_amount: Money.format(purchase.total_amount),
      paid_amount: Money.format(purchase.paid_total(this_month)),
      remaining: Money.format(remaining),
      monthly_amount: (Money.format(purchase.monthly_amount) if purchase.monthly_amount),
      bucket_id: purchase.bucket_id,
      bucket_name: purchase.bucket&.name,
      bucket_color: purchase.bucket&.color,
      started_on: purchase.started_on.iso8601,
      # Paid off: completed at a month close or by a payment, or nothing left already.
      paid_off: purchase.completed? || remaining.zero?,
      payments_left: (purchase.payments_left unless purchase.completed?),
      last_payment_month: purchase.last_payment_month&.iso8601,
      note: purchase.note
    }
    data[:payments] = payments(purchase) if include_payments
    data
  end

  # Every payment: still-expected ones first, then the paid ones newest first.
  # Outside buckets (upfront, extra, before the app) and from buckets
  # (expenses linked to the purchase).
  def self.payments(purchase)
    outside = purchase.purchase_payments.map do |payment|
      { kind: payment.source, status: "paid", amount: Money.format(payment.amount),
        date: payment.paid_on.iso8601, description: payment.description }
    end
    from_buckets = purchase.expenses.includes(:bucket, :month).map do |expense|
      { kind: "bucket", status: expense.confirmed? ? "paid" : "expected", amount: Money.format(expense.amount),
        date: (expense.spent_on || expense.month.starts_on).iso8601, description: expense.description,
        expense_id: expense.id, bucket_name: expense.bucket.name, bucket_color: expense.bucket.color }
    end
    (outside + from_buckets).sort_by { [ it[:status] == "expected" ? 1 : 0, it[:date] ] }.reverse
  end
end
