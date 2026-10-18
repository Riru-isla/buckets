# The savings fund: balance, how much of it is free or set aside for goals,
# the goals and the latest movements.
module SavingsFundSerializer
  HISTORY_LIMIT = 200

  def self.call(household)
    household.reload
    goals = household.savings_goals.active.ordered.to_a
    set_aside = goals.sum(&:amount)
    movements = household.savings_movements.includes(:bucket, :created_by, :savings_goal).newest_first.limit(HISTORY_LIMIT)
    {
      balance: Money.format(household.savings_balance),
      set_aside: Money.format(set_aside),
      free: Money.format(household.savings_balance - set_aside),
      goals: goals.map { SavingsGoalSerializer.call(it) },
      movements: movements.map { SavingsMovementSerializer.call(it) }
    }
  end
end
