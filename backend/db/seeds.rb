# Demo data for local development. All people, emails and amounts are fictional.
#
# Fresh start (drops the dev database, recreates it and runs this file):
#   bin/rails db:reset
# Or on an existing database (only fills in what's missing, safe to re-run):
#   bin/rails db:seed
#
# Log in as demo.owner@example.test / password123
# (demo.partner@example.test / password123 is a second member of the same household)
#
# A fresh household gets HISTORY_MONTHS closed months before the current one,
# built with the app's own logic (repeating expenses, purchases, month close),
# so analytics have something to show. Random amounts use a fixed seed: every
# reset produces the same data.
# Never in production: db:prepare would otherwise fill a new production database
# with demo data. SEED_DEMO=1 overrides it (e.g. for a throwaway demo server).
if Rails.env.production? && ENV["SEED_DEMO"] != "1"
  puts "Skipping the demo seeds in production."
  return
end

return unless Rails.env.development?

PASSWORD = "password123".freeze
HISTORY_MONTHS = 5
rng = Random.new(2026)

owner = User.find_by(email: "demo.owner@example.test") ||
        User.create!(email: "demo.owner@example.test", password: PASSWORD, display_name: "Demo", role: :owner,
                     household: Household.create!(name: "Demo home"))
household = owner.household
partner = User.find_by(email: "demo.partner@example.test") ||
          User.create!(email: "demo.partner@example.test", password: PASSWORD, display_name: "Partner",
                       role: :member, household: household)

# A brand-new household starts its history HISTORY_MONTHS back: its first
# (still empty) month is moved there before anything is added to it.
fresh = household.expenses.none? && household.months.one?
if fresh
  first = Date.current.beginning_of_month << HISTORY_MONTHS
  household.current_month.update!(starts_on: first, opened_on: first)
end

# 3000 of income split into three buckets of 1000. The Savings bucket pays
# the purchases; whatever is left in it goes to the savings fund at month close.
{ "Savings" => [ :savings, "teal" ], "Fixed expenses" => [ :spending, "blue" ],
  "Day to day" => [ :spending, "violet" ] }.each do |name, (kind, color)|
  household.buckets.active.find_by(name: name) ||
    household.buckets.create!(name: name, kind: kind, monthly_amount: "1000.00", color: color)
end
household.income_sources.active.find_by(name: "Main job") ||
  household.income_sources.create!(name: "Main job", expected_amount: "3000.00")

if household.savings_movements.none?
  SavingsMovement.record!(household: household, kind: :deposit, amount: "1200.00", created_by: owner,
                          description: "Savings before using Buckets", occurred_on: household.months.minimum(:starts_on))
end

bucket = ->(name) { household.buckets.active.find_by!(name: name) }
category = ->(name) { household.categories.find_by!(name: name) }
money = ->(amount) { format("%.2f", amount) }
between = ->(low, high) { (rng.rand(low.to_f..high.to_f) * 100).round / 100.0 }
# Day N of a month, never past its end and never in the future.
on_day = ->(month, day) { [ month.starts_on + (day - 1), month.ends_on, Date.current ].min }

spend = lambda do |bucket_name, category_name, description, amount, day, tags: [], repeats: false, user: owner|
  month = household.current_month
  Expenses::Create.call(
    household: household, user: user, repeats_monthly: repeats,
    attributes: { bucket: bucket.call(bucket_name), category: category.call(category_name), description: description,
                  amount: money.call(amount), tag_names: tags, spent_on: on_day.call(month, day) }
  )
end

# Marks this month's expected copy of a repeating expense as paid.
pay = lambda do |description, day, amount: nil|
  month = household.current_month
  month.expenses.expected.find_by!(description: description)
       .confirm!(amount: amount && money.call(amount), spent_on: on_day.call(month, day))
end

# Everyday spending of a month; `index` makes some months different.
day_to_day = lambda do |index, current|
  last_day = current ? Date.current.day : 28
  [ 2, 9, 16, 23 ].select { it <= last_day }.each_with_index do |day, week|
    shop = week.even? ? "Mercadona" : "Lidl"
    spend.call("Day to day", "Groceries", shop, between.call(65, 118), day, tags: %w[weekly],
               user: week == 1 ? partner : owner)
  end
  rng.rand(1..3).times { |n| spend.call("Day to day", "Dining out", [ "Lunch with friends", "Sushi night", "Tapas" ][n], between.call(22, 55), 4 + n * 7) }
  [ 3, 10, 17, 24 ].select { it <= last_day }.each { |day| spend.call("Day to day", "Dining out", "Coffee", between.call(3.5, 7), day, tags: %w[coffee]) }
  spend.call("Day to day", "Transport", "Metro card top-up", 20, 6)
  spend.call("Day to day", "Leisure", "Cinema", between.call(14, 22), 15, tags: %w[friends]) if index.odd?
  spend.call("Day to day", "Health", "Pharmacy", between.call(8, 25), 12) if index % 3 == 0
  spend.call("Day to day", "Shopping", "Clothes", between.call(35, 90), 20) if index == 2
  case index
  when 1 # a normal hobby month
    spend.call("Day to day", "Hobbies", "Citadel paints", 18.75, 13, tags: %w[warhammer])
  when 3 # the splurge: Day to day ends over budget
    spend.call("Day to day", "Hobbies", "Games Workshop army box", 189.00, 11, tags: %w[warhammer])
    spend.call("Day to day", "Hobbies", "Citadel paints", 37.50, 12, tags: %w[warhammer])
    spend.call("Day to day", "Hobbies", "Warhammer tournament", 45.00, 19, tags: %w[warhammer friends])
    spend.call("Day to day", "Dining out", "Birthday dinner", 120.00, 21, tags: %w[gift])
    spend.call("Day to day", "Shopping", "Birthday present", 89.90, 18, tags: %w[gift])
    spend.call("Day to day", "Leisure", "Concert tickets", 95.00, 22, tags: %w[friends])
    spend.call("Day to day", "Groceries", "Big Costco shop", 210.40, 24)
  when HISTORY_MONTHS # this month
    spend.call("Day to day", "Hobbies", "Games Workshop", 57.50, 11, tags: %w[warhammer])
    spend.call("Day to day", "Hobbies", "Citadel paints", 18.75, 13, tags: %w[warhammer])
  end
end

if fresh
  (0..HISTORY_MONTHS).each do |index|
    month = household.current_month
    current = index == HISTORY_MONTHS
    salary = index == 2 ? 3150 : 3000 # one month with a small bonus
    household.income_sources.find_by!(name: "Main job").current_entry.update!(real_amount: money.call(salary))

    if index.zero?
      # Bills that repeat every month, first paid in the first month.
      spend.call("Fixed expenses", "Housing", "Rent", 650, 1, repeats: true)
      spend.call("Fixed expenses", "Health", "Gym", 35, 2, tags: %w[sport], repeats: true)
      spend.call("Fixed expenses", "Subscriptions", "Netflix", 12.99, 3, tags: %w[tv], repeats: true)
      spend.call("Fixed expenses", "Housing", "Home insurance", 22.50, 4, tags: %w[insurance], repeats: true)
      spend.call("Fixed expenses", "Subscriptions", "Spotify", 10.99, 5, tags: %w[music], repeats: true)
      spend.call("Fixed expenses", "Utilities", "Electricity", between.call(55, 75), 8, repeats: true)
      spend.call("Fixed expenses", "Utilities", "Internet & phone", 45, 10, repeats: true)
      spend.call("Fixed expenses", "Utilities", "Water", between.call(24, 32), 12, repeats: true)

      # A loan already being paid off: 900 paid before using the app, 300 a month from Savings.
      Purchases::Create.call(
        household: household, user: owner, first_payment: "this_month",
        attributes: { name: "Revolut loan", category_id: category.call("Other").id, total_amount: "3000.00",
                      monthly_amount: "300.00", bucket_id: bucket.call("Savings").id, started_on: month.starts_on.prev_year },
        upfront: { amount: "900.00", source: "before_tracking" }
      )
      pay.call("Revolut loan payment", 1)
    else
      if index == 2 # Netflix gets more expensive from this month on
        household.recurring_expenses.active.find_by!(description: "Netflix").update!(amount: "14.99")
        household.current_month.expenses.expected.find_by!(description: "Netflix").update!(amount: "14.99")
      end
      [ [ "Rent", 1 ], [ "Gym", 2 ], [ "Netflix", 3 ], [ "Home insurance", 4 ], [ "Spotify", 5 ],
        [ "Revolut loan payment", 1 ] ].each { |description, day| pay.call(description, day) }
      pay.call("iPhone payment", 5) if index > 3
      # This month the variable bills haven't arrived yet: they stay expected.
      unless current
        pay.call("Electricity", 8, amount: between.call(55, 80))
        pay.call("Internet & phone", 10)
        pay.call("Water", 12, amount: between.call(24, 34))
      end
    end

    day_to_day.call(index, current)

    if index == 2 # the e-drum kit, bought outright from savings
      Purchases::Create.call(
        household: household, user: owner,
        attributes: { name: "E-drum kit", category_id: category.call("Hobbies").id, total_amount: "800.00",
                      started_on: on_day.call(month, 15), note: "Roland TD-07" },
        upfront: { amount: "800.00", source: "savings" }
      )
    end
    if index == 3 # the iPhone: 300 upfront from savings, then 200 a month from Savings
      Purchases::Create.call(
        household: household, user: owner, first_payment: "next_month",
        attributes: { name: "iPhone", category_id: category.call("Shopping").id, total_amount: "1300.00",
                      monthly_amount: "200.00", bucket_id: bucket.call("Savings").id, started_on: on_day.call(month, 18) },
        upfront: { amount: "300.00", source: "savings" }
      )
    end

    next if current

    # Close the month: every leftover goes to the savings fund, overspending is covered from it.
    Months::Close.call(month, today: month.starts_on.next_month,
                              leftovers: month.bucket_allocations.map { { bucket_id: it.bucket_id, action: "to_savings" } })
  end
end

# Goals: part of the fund set aside for something; the rest stays free.
if household.savings_goals.none?
  household.savings_goals.new(name: "BMW 1300 GSA", amount: "2000.00", target_amount: "6000.00").save_setting_aside!
  household.savings_goals.new(name: "New phone", amount: "400.00").save_setting_aside!
end

month = household.current_month
puts "Demo data ready for #{month.starts_on.strftime('%B %Y')}: log in as demo.owner@example.test / #{PASSWORD}"
puts "  #{household.months.closed.count} closed months of history, savings fund #{Money.format(household.reload.savings_balance)}"
MonthSerializer.call(month)[:allocations].each do |a|
  puts format("  %-15s %8s planned, %8s spent, %8s still expected", a[:bucket_name], a[:amount], a[:spent], a[:expected])
end
puts "  Savings: #{Money.format(household.free_savings)} free, goals: " +
     household.savings_goals.active.ordered.map { "#{it.name} #{Money.format(it.amount)}" }.join(", ")
household.purchases.order(:started_on).each do |purchase|
  puts format("  Purchase %-14s %8s of %8s paid%s", purchase.name, Money.format(purchase.paid_total),
              Money.format(purchase.total_amount), purchase.completed? ? " (paid off)" : "")
end
