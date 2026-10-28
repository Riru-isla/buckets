class AddOpenedOnToMonths < ActiveRecord::Migration[8.1]
  # The day a month's budget actually started: when its paycheck arrived, which
  # can be before the 1st (e.g. November's on 28 October). Months keep their
  # name (starts_on, the 1st); existing ones started on their 1st.
  def up
    add_column :months, :opened_on, :date
    execute "UPDATE months SET opened_on = starts_on"
    change_column_null :months, :opened_on, false
  end

  def down
    remove_column :months, :opened_on
  end
end
