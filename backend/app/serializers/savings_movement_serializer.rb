module SavingsMovementSerializer
  def self.call(movement)
    {
      id: movement.id,
      kind: movement.kind,
      amount: Money.format(movement.amount),
      balance_after: Money.format(movement.balance_after),
      description: movement.description,
      occurred_on: movement.occurred_on.iso8601,
      month_id: movement.month_id,
      bucket_id: movement.bucket_id,
      bucket_color: movement.bucket&.color,
      created_by: movement.created_by&.display_name
    }
  end
end
