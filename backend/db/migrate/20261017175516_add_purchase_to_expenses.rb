class AddPurchaseToExpenses < ActiveRecord::Migration[8.1]
  def change
    add_reference :expenses, :purchase, foreign_key: true
    add_reference :recurring_expenses, :purchase, foreign_key: true
  end
end
