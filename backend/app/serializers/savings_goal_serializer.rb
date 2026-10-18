module SavingsGoalSerializer
  def self.call(goal)
    {
      id: goal.id,
      name: goal.name,
      amount: Money.format(goal.amount),
      target_amount: (Money.format(goal.target_amount) if goal.target_amount),
      # What the target still needs (nil without a target).
      remaining: (Money.format(goal.remaining) if goal.target_amount),
      position: goal.position
    }
  end
end
