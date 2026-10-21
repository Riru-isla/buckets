require "rails_helper"

RSpec.describe "Form prefills" do
  let(:household) { create(:household) }
  let!(:fixed) { create(:bucket, household: household, name: "Fixed expenses") }
  let(:subscriptions) { household.categories.find_by!(name: "Subscriptions") }

  describe Assistant::Prefill::Expense do
    subject(:prefill) { described_class.new(household) }

    it "fills in a repeating expense, not paid yet, preferring what the user said over history" do
      other = create(:bucket, household: household)
      create(:expense, household: household, description: "Netflix", bucket: other)

      action = prefill.action(description: "Netflix", amount: 12.99, bucket: "fixed expenses",
                              category: "subscriptions", repeats_monthly: true)

      expect(action).to eq(type: "prefill", form: "expense", path: "/expenses/new",
                           values: { description: "Netflix", amount: "12.99", bucket_id: fixed.id,
                                     category_id: subscriptions.id, paid: false, repeats_monthly: true })
    end

    it "fills in a one-off expense as paid, using history when the user didn't say" do
      create(:expense, household: household, description: "Gym", bucket: fixed, category: subscriptions)

      expect(prefill.action(description: "Gym", amount: 35)[:values])
        .to include(bucket_id: fixed.id, category_id: subscriptions.id, paid: true, repeats_monthly: false)
      expect(prefill.action(description: "Rent", amount: 650, repeats_monthly: true, paid: true)[:values])
        .to include(paid: true)
    end
  end

  describe Assistant::Prefill::IncomeSource do
    subject(:prefill) { described_class.new(household) }

    it "fills in a new income, refusing one that exists or has no amount" do
      expect(prefill.action(name: " Salary ", expected_amount: "3000"))
        .to eq(type: "prefill", form: "income_source", path: "/plan", values: { name: "Salary", expected_amount: "3000.00" })

      create(:income_source, household: household, name: "Salary")
      expect { prefill.values(name: "salary", expected_amount: 1) }.to raise_error(Assistant::Prefill::Invalid, /already an income/)
      expect { prefill.values(name: "Bonus", expected_amount: nil) }.to raise_error(Assistant::Prefill::Invalid, "expected_amount is needed.")
      expect { prefill.values(name: " ", expected_amount: 1) }.to raise_error(Assistant::Prefill::Invalid, "name can't be empty.")
    end
  end

  describe Assistant::Prefill::Bucket do
    subject(:prefill) { described_class.new(household) }

    it "fills in a new bucket, spending by default" do
      expect(prefill.action(name: "Day to day", monthly_amount: 1000))
        .to eq(type: "prefill", form: "bucket", path: "/plan",
               values: { name: "Day to day", kind: "spending", monthly_amount: "1000.00" })
    end

    it "explains what to fix" do
      {
        { name: "FIXED EXPENSES", monthly_amount: 1 } => /already a bucket/,
        { name: "Fun", monthly_amount: 1, kind: "fun" } => "kind must be spending or savings.",
        { name: "Fun", monthly_amount: "" } => "monthly_amount is needed.",
        { name: "Fun", monthly_amount: 0 } => "monthly_amount must be more than 0.",
        { name: "Fun", monthly_amount: "lots" } => "monthly_amount must be an amount like 1500 or 99.90."
      }.each do |args, message|
        expect { prefill.values(**args) }.to raise_error(Assistant::Prefill::Invalid, message)
      end
    end
  end

  describe Assistant::Prefill::Setup do
    subject(:setup) { described_class.new(household) }

    it "orders the steps income, buckets, repeating expenses, naming buckets from the app or the plan" do
      action = setup.action(
        income_sources: [ { "name" => "Salary", "amount" => 3000 } ],
        buckets: [ { "name" => "Day to day", "amount" => 1300 }, { "name" => "Savings", "amount" => 700, "kind" => "savings" } ],
        repeating_expenses: [
          { "description" => "Rent", "amount" => 650, "bucket" => "fixed expenses", "category" => "Housing" },
          { "description" => "Netflix", "amount" => "12,99", "bucket" => "day to day", "category" => "Toys" },
          { "description" => "Gym", "amount" => 35 }
        ]
      )

      expect(action[:type]).to eq("setup")
      expect(action[:steps].map { it[:title] }).to eq([ "Income: Salary", "Bucket: Day to day", "Bucket: Savings",
                                                       "Repeating expense: Rent", "Repeating expense: Netflix",
                                                       "Repeating expense: Gym" ])
      expect(action[:steps][0]).to eq(form: "income_source", path: "/plan", title: "Income: Salary",
                                      values: { name: "Salary", expected_amount: "3000.00" })
      expect(action[:steps][2][:values]).to eq(name: "Savings", monthly_amount: "700.00", kind: "savings")
      expect(action[:steps][3]).to include(form: "expense", path: "/expenses/new")
      expect(action[:steps][3][:values]).to eq(description: "Rent", amount: "650.00", bucket_name: "Fixed expenses",
                                               category_name: "Housing", paid: false, repeats_monthly: true)
      expect(action[:steps][4][:values]).to include(bucket_name: "Day to day", amount: "12.99")
      expect(action[:steps][4][:values]).not_to have_key(:category_name)
      expect(action[:steps][5][:values]).not_to have_key(:bucket_name)
      expect(action[:skipped]).to eq([])
    end

    it "leaves out what already exists" do
      create(:income_source, household: household, name: "Salary")
      create(:recurring_expense, household: household, bucket: fixed, description: "Netflix")

      action = setup.action(income_sources: [ { "name" => "salary", "amount" => 3000 } ],
                            buckets: [ { "name" => "Fixed expenses", "amount" => 1000 } ],
                            repeating_expenses: [ { "description" => "netflix", "amount" => 13 },
                                                  { "description" => "Gym", "amount" => 35 } ])

      expect(action[:steps].map { it[:title] }).to eq([ "Repeating expense: Gym" ])
      expect(action[:skipped]).to eq([ "income salary (already in the app)", "bucket Fixed expenses (already in the app)",
                                       "repeating expense netflix (already in the app)" ])
    end

    it "explains what to fix" do
      too_many = Array.new(41) { |i| { "name" => "Bucket #{i}", "amount" => 1 } }
      {
        {} => /Nothing to set up/,
        { buckets: too_many } => "That's more than 40 steps; set up the main things first.",
        { buckets: [ { "name" => "Fun", "amount" => 1, "kind" => "fun" } ] } => "Fun: kind must be spending or savings.",
        { income_sources: [ { "name" => "Salary" } ] } => "Salary: amount is needed.",
        { repeating_expenses: [ { "description" => "Rent", "amount" => 1, "bucket" => "Housing" } ] } =>
          "Rent is paid from \"Housing\", which is neither a bucket in the app nor in this plan.",
        { repeating_expenses: [ { "description" => "", "amount" => 1 } ] } => "description can't be empty."
      }.each do |args, message|
        expect { setup.action(**args) }.to raise_error(Assistant::Prefill::Invalid, message)
      end
    end
  end
end
