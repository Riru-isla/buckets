# Demo data for local development. All people, emails and amounts are fictional.
#
# Fresh start (drops the dev database, recreates it and runs this file):
#   bin/rails db:reset
# Or on an existing database (only fills in what's missing, safe to re-run):
#   bin/rails db:seed
#
# Log in as demo.owner@example.test / password123
# (demo.partner@example.test / password123 is a second member of the same household)
return unless Rails.env.development?

PASSWORD = "password123".freeze

owner = User.find_by(email: "demo.owner@example.test") ||
        User.create!(email: "demo.owner@example.test", password: PASSWORD, display_name: "Demo", role: :owner,
                     household: Household.create!(name: "Demo home"))
household = owner.household
User.find_by(email: "demo.partner@example.test") ||
  User.create!(email: "demo.partner@example.test", password: PASSWORD, display_name: "Partner", role: :member,
               household: household)

month = household.current_month!
# Day N of the open month, never in the future (so seeding mid-month looks real).
day = ->(n) { [ month.starts_on + (n - 1), Date.current ].min }

# 3000 of income split into three buckets of 1000.
{ "Savings" => [ :savings, "teal" ], "Fixed expenses" => [ :spending, "blue" ],
  "Day to day" => [ :spending, "violet" ] }.each do |name, (kind, color)|
  household.buckets.active.find_by(name: name) ||
    household.buckets.create!(name: name, kind: kind, monthly_amount: "1000.00", color: color)
end

job = household.income_sources.active.find_by(name: "Main job") ||
      household.income_sources.create!(name: "Main job", expected_amount: "3000.00")
salary = job.current_entry
salary.update!(real_amount: "3000.00") if salary.real_amount.nil? # payday was the 1st

# Money already saved before using the app, so the savings fund isn't empty.
if household.savings_movements.none?
  SavingsMovement.record!(household: household, kind: :deposit, amount: "1200.00", created_by: owner,
                          description: "Savings before using Buckets", occurred_on: month.starts_on)
end

if month.expenses.none?
  buckets = household.buckets.active.index_by(&:name)
  categories = household.categories.active.index_by(&:name)

  [
    # bucket,          category,        description,              amount,  day, tags,          status,     repeats
    # Fixed expenses: 8 of them, so the panel shows "See all"; three bills not paid yet.
    [ "Fixed expenses", "Housing",       "Rent",                   "650.00",  1, [],             :confirmed, true ],
    [ "Fixed expenses", "Health",        "Gym",                     "35.00",  2, %w[sport],      :confirmed, true ],
    [ "Fixed expenses", "Subscriptions", "Netflix",                 "12.99",  3, %w[tv],         :confirmed, true ],
    [ "Fixed expenses", "Housing",       "Home insurance",          "22.50",  4, %w[insurance],  :confirmed, true ],
    [ "Fixed expenses", "Subscriptions", "Spotify",                 "10.99",  5, %w[music],      :confirmed, true ],
    [ "Fixed expenses", "Utilities",     "Electricity",             "64.20", nil, [],            :expected,  true ],
    [ "Fixed expenses", "Utilities",     "Internet & phone",        "45.00", nil, [],            :expected,  true ],
    [ "Fixed expenses", "Utilities",     "Water",                   "28.40", nil, [],            :expected,  true ],
    # Savings: the monthly transfer.
    [ "Savings",        "Other",         "Transfer to savings account", "500.00", 1, [],         :confirmed, true ],
    # Day to day: everyday spending.
    [ "Day to day",     "Groceries",     "Mercadona",               "62.35",  2, %w[weekly],     :confirmed, false ],
    [ "Day to day",     "Dining out",    "Lunch with friends",      "28.50",  4, [],             :confirmed, false ],
    [ "Day to day",     "Transport",     "Metro card top-up",       "20.00",  6, [],             :confirmed, false ],
    [ "Day to day",     "Groceries",     "Mercadona",               "48.90",  9, %w[weekly],     :confirmed, false ],
    [ "Day to day",     "Hobbies",       "Games Workshop",          "57.50", 11, %w[warhammer],  :confirmed, false ],
    [ "Day to day",     "Health",        "Pharmacy",                "14.80", 12, [],             :confirmed, false ],
    [ "Day to day",     "Hobbies",       "Citadel paints",          "18.75", 13, %w[warhammer],  :confirmed, false ],
    [ "Day to day",     "Leisure",       "Cinema",                  "17.00", 15, %w[friends],    :confirmed, false ],
    [ "Day to day",     "Groceries",     "Mercadona",               "71.10", 16, %w[weekly],     :confirmed, false ]
  ].each do |bucket, category, description, amount, day_of_month, tags, status, repeats|
    Expenses::Create.call(
      household: household, user: owner, repeats_monthly: repeats,
      attributes: { bucket: buckets.fetch(bucket), category: categories.fetch(category), description: description,
                    amount: amount, status: status, tag_names: tags,
                    spent_on: (day.call(day_of_month) if status == :confirmed) }
    )
  end
end

# Something already being paid off: part paid before using the app, the rest
# 300 a month from the Savings bucket (expected this month).
unless household.purchases.exists?(name: "Revolut loan")
  Purchases::Create.call(
    household: household, user: owner, first_payment: "this_month",
    attributes: { name: "Revolut loan", category_id: household.categories.find_by!(name: "Other").id,
                  total_amount: "3000.00", monthly_amount: "300.00",
                  bucket_id: household.buckets.active.find_by!(name: "Savings").id, started_on: month.starts_on.prev_year },
    upfront: { amount: "1200.00", source: "before_tracking" }
  )
end

summary = MonthSerializer.call(month)
puts "Savings fund: #{Money.format(household.reload.savings_balance)}"
puts "Demo data ready for #{month.starts_on.strftime('%B %Y')}: log in as demo.owner@example.test / #{PASSWORD}"
summary[:allocations].each do |a|
  puts format("  %-15s %8s planned, %8s spent, %8s still expected", a[:bucket_name], a[:amount], a[:spent], a[:expected])
end
