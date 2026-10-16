# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).
#
# Example:
#
#   ["Action", "Comedy", "Drama", "Horror"].each do |genre_name|
#     MovieGenre.find_or_create_by!(name: genre_name)
#   end

# Demo data for local development (all names/emails are fictional).
# Safe to run repeatedly: it only fills in what's missing.
#   bin/rails db:seed  ->  log in as demo.owner@example.test / password123
return unless Rails.env.development?

demo = User.find_by(email: "demo.owner@example.test") ||
       User.create!(email: "demo.owner@example.test", password: "password123", display_name: "Demo", role: :owner,
                    household: Household.create!(name: "Demo home"))
household = demo.household
month = household.current_month!

{ "Savings" => [ :savings, "1000.00" ], "Fixed expenses" => [ :spending, "1000.00" ],
  "Day to day" => [ :spending, "1000.00" ] }.each do |name, (kind, amount)|
  household.buckets.active.find_by(name: name) || household.buckets.create!(name: name, kind: kind, monthly_amount: amount)
end
household.income_sources.active.find_by(name: "Main job") ||
  household.income_sources.create!(name: "Main job", expected_amount: "3000.00")

if month.expenses.none?
  buckets = household.buckets.active.index_by(&:name)
  categories = household.categories.active.index_by(&:name)
  day = ->(n) { [ month.starts_on + (n - 1), Date.current ].min }

  [
    # bucket, category, description, amount, day of month, tags, status, repeats
    [ "Fixed expenses", "Housing", "Rent", "850.00", 1, [], :confirmed, true ],
    [ "Fixed expenses", "Subscriptions", "Netflix", "12.99", 3, %w[tv], :confirmed, true ],
    [ "Fixed expenses", "Subscriptions", "Spotify", "10.99", 5, %w[music], :confirmed, true ],
    [ "Fixed expenses", "Utilities", "Electricity", "64.20", nil, [], :expected, true ],
    [ "Fixed expenses", "Utilities", "Internet & phone", "45.00", nil, [], :expected, true ],
    [ "Day to day", "Groceries", "Mercadona", "62.35", 2, %w[weekly], :confirmed, false ],
    [ "Day to day", "Dining out", "Lunch with friends", "28.50", 4, [], :confirmed, false ],
    [ "Day to day", "Transport", "Metro card top-up", "20.00", 6, [], :confirmed, false ],
    [ "Day to day", "Groceries", "Mercadona", "48.90", 9, %w[weekly], :confirmed, false ],
    [ "Day to day", "Hobbies", "Games Workshop", "57.50", 11, %w[warhammer], :confirmed, false ],
    [ "Day to day", "Hobbies", "Citadel paints", "18.75", 13, %w[warhammer], :confirmed, false ],
    [ "Day to day", "Groceries", "Mercadona", "71.10", 16, %w[weekly], :confirmed, false ],
    [ "Savings", "Other", "Transfer to savings account", "500.00", 1, [], :confirmed, true ]
  ].each do |bucket, category, description, amount, day_of_month, tags, status, repeats|
    Expenses::Create.call(
      household: household, user: demo, repeats_monthly: repeats,
      attributes: { bucket: buckets.fetch(bucket), category: categories.fetch(category), description: description,
                    amount: amount, status: status, tag_names: tags,
                    spent_on: (day.call(day_of_month) if status == :confirmed) }
    )
  end
end

puts "Demo data ready: demo.owner@example.test (#{month.expenses.count} expenses in #{month.starts_on.strftime('%B %Y')})"
