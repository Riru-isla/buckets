require "rails_helper"

RSpec.describe Insights::Report do
  let(:household) { travel_to(Date.new(2026, 9, 3)) { create(:household) } }
  let!(:day_to_day) { create(:bucket, household: household, name: "Day to day", color: "violet", monthly_amount: "1000.00") }
  let!(:fixed) { create(:bucket, household: household, name: "Fixed", monthly_amount: "800.00") }
  let!(:job) { create(:income_source, household: household, name: "Job", expected_amount: "3000.00") }
  let(:groceries) { household.categories.find_by!(name: "Groceries") }
  let(:hobbies) { household.categories.find_by!(name: "Hobbies") }
  let(:utilities) { household.categories.find_by!(name: "Utilities") }

  def spend(description, amount, category: groceries, bucket: day_to_day, **options)
    create(:expense, household: household, bucket: bucket, category: category, description: description,
                     amount: amount, **options)
  end

  # September (closed): groceries 300, utilities 80, leftovers to savings.
  # October (open, "so far"): groceries 250, hobbies 120 (#warhammer), utilities still expected.
  let!(:september) do
    month = household.current_month
    job.current_entry.update!(real_amount: "3000.00")
    spend("Lidl", "100.00")
    spend("Lidl", "100.00")
    spend("Mercadona", "100.00")
    spend("Electricity", "80.00", category: utilities, bucket: fixed, tag_names: %w[home])
    spend("Paints", "20.00", category: hobbies, status: :expected, spent_on: nil) # never paid: doesn't count
    Months::Close.call(month, today: Date.new(2026, 10, 1),
                              leftovers: [ { bucket_id: day_to_day.id, action: "to_savings" },
                                           { bucket_id: fixed.id, action: "to_savings" } ])
    month.reload
  end
  let(:october) { household.current_month }

  before do
    spend("Lidl", "90.00")
    spend("Mercadona", "160.00")
    spend("Games Workshop", "120.00", category: hobbies, tag_names: %w[warhammer])
    spend("Electricity", "75.00", category: utilities, bucket: fixed, status: :expected, spent_on: nil)
  end

  subject(:report) { described_class.call(october) }

  it "describes the month and the one before" do
    expect(report).to include(
      month: { id: october.id, year: 2026, month: 10, status: "open", so_far: true },
      previous: { id: september.id, year: 2026, month: 9, status: "closed" },
      average_of: 1,
      change_threshold: "10.00"
    )
  end

  it "totals income, spending, purchase payments and savings" do
    expect(report[:totals]).to eq(
      income: "0.00", spent: "370.00", previous_spent: "380.00", average_spent: "380.00",
      purchase_payments: "0.00", saved: nil, savings_balance: "1420.00"
    )
  end

  it "says what a closed month saved" do
    expect(described_class.call(september)[:totals]).to include(saved: "1420.00", income: "3000.00", average_spent: nil)
  end

  it "compares each bucket" do
    expect(report[:buckets]).to eq([
      { bucket_id: day_to_day.id, name: "Day to day", color: "violet", planned: "1000.00",
        spent: "370.00", previous_spent: "300.00", average_spent: "300.00" },
      { bucket_id: fixed.id, name: "Fixed", color: fixed.color, planned: "800.00",
        spent: "0.00", previous_spent: "80.00", average_spent: "80.00" }
    ])
  end

  it "compares categories used this month or last, biggest first, with their trend" do
    expect(report[:categories]).to eq([
      { category_id: groceries.id, name: "Groceries", spent: "250.00", previous_spent: "300.00",
        average_spent: "300.00", trend: %w[300.00 250.00] },
      { category_id: hobbies.id, name: "Hobbies", spent: "120.00", previous_spent: "0.00",
        average_spent: "0.00", trend: %w[0.00 120.00] },
      { category_id: utilities.id, name: "Utilities", spent: "0.00", previous_spent: "80.00",
        average_spent: "80.00", trend: %w[80.00 0.00] }
    ])
  end

  describe "changes" do
    it "explains increases with what is new or bigger" do
      hobbies_change = report[:changes].find { it[:name] == "Hobbies" }
      expect(hobbies_change).to eq(
        category_id: hobbies.id, name: "Hobbies", change: "120.00",
        expenses: [ { description: "Games Workshop", change: "120.00", kind: "new", times: 1, previous_times: 0 } ]
      )
    end

    it "explains decreases with what is smaller, gone, or not paid yet" do
      changes = report[:changes].index_by { it[:name] }
      expect(changes["Groceries"][:expenses]).to eq([
        { description: "Lidl", change: "-110.00", kind: "less", times: 1, previous_times: 2 }
      ])
      expect(changes["Utilities"][:expenses]).to eq([
        { description: "Electricity", change: "-80.00", kind: "not_paid_yet", times: 0, previous_times: 1 }
      ])
    end

    it "lists increases first, biggest change first" do
      expect(report[:changes].map { it[:name] }).to eq(%w[Hobbies Utilities Groceries]) # -80 before -50
    end

    it "marks expenses that simply didn't come back as gone" do
      household.current_month.expenses.expected.destroy_all
      utilities_change = described_class.call(october)[:changes].find { it[:name] == "Utilities" }
      expect(utilities_change[:expenses].sole).to include(kind: "gone")
    end

    it "leave out differences smaller than 10, either way" do
      leisure = household.categories.find_by!(name: "Leisure")
      spend("Cinema", "9.99", category: leisure)         # +9.99: not shown
      spend("Lidl", "40.01")                             # groceries now -9.99 vs September: not shown
      spend("Games Workshop", "10.00", category: hobbies) # hobbies stays well over

      names = described_class.call(october)[:changes].map { it[:name] }
      expect(names).to eq(%w[Hobbies Utilities])
    end

    it "show a difference of exactly 10" do
      leisure = household.categories.find_by!(name: "Leisure")
      spend("Cinema", "10.00", category: leisure)
      expect(described_class.call(october)[:changes].map { it[:name] }).to include("Leisure")
    end

    it "are empty without a previous month" do
      expect(described_class.call(household.months.order(:starts_on).first)[:changes]).to eq([])
    end
  end

  it "totals tags this month, last month and over the trend" do
    expect(report[:tags]).to eq([
      { name: "warhammer", spent: "120.00", previous_spent: "0.00", total: "120.00", months: 2 },
      { name: "home", spent: "0.00", previous_spent: "80.00", total: "80.00", months: 2 }
    ])
  end

  it "shows plan, spending, income and savings per month" do
    expect(report[:trend]).to eq([
      { id: september.id, year: 2026, month: 9, status: "closed", planned: "1800.00", spent: "380.00",
        income: "3000.00", expected_income: "3000.00", saved: "1420.00", so_far: false },
      { id: october.id, year: 2026, month: 10, status: "open", planned: "1800.00", spent: "370.00",
        income: "0.00", expected_income: "3000.00", saved: nil, so_far: true }
    ])
  end

  it "counts purchase payments made from buckets" do
    purchase = create(:purchase, household: household)
    spend("Phone payment", "50.00", purchase: purchase)
    expect(described_class.call(october)[:totals][:purchase_payments]).to eq("50.00")
  end

  it "uses at most 6 months of trend and 3 for the average, and ignores later months" do
    6.times { |i| Months::Close.call(household.current_month, today: Date.new(2026, 11, 1) >> i) }
    months = household.months.order(:starts_on).to_a
    report = described_class.call(months[-2])

    expect(report[:trend].map { it[:id] }).to eq(months[-7..-2].map(&:id))
    expect(report[:average_of]).to eq(3)
  end
end
