require "rails_helper"

RSpec.describe Assistant::Tools do
  subject(:tools) { described_class.new(household) }

  let(:household) { create(:household) }
  let(:month) { household.current_month! }

  def data(name, input = {})
    result = tools.call(name, input)
    expect(result[:is_error]).to be(false), result[:content]
    JSON.parse(result[:content]).fetch("data")
  end

  def error(name, input = {})
    result = tools.call(name, input)
    expect(result[:is_error]).to be(true)
    JSON.parse(result[:content]).fetch("error")
  end

  it "offers read tools and form prefills, each with a closed schema" do
    expect(tools.definitions.map { it[:name] })
      .to eq(%w[list_months get_month get_insights list_expenses get_overview get_savings prefill_purchase_form
                prefill_expense_form prefill_income_form prefill_bucket_form plan_setup list_purchases])
    expect(tools.definitions.map { it[:input_schema][:additionalProperties] }).to all(be(false))
  end

  describe "guardrails" do
    it "rejects tools that don't exist" do
      expect(error("delete_expense")).to match(/Unknown tool "delete_expense". Available: list_months/)
    end

    it "checks true/false values and lists of items, item by item" do
      expect(error("prefill_expense_form", { "description" => "Rent", "amount" => 650, "repeats_monthly" => "yes" }))
        .to eq("repeats_monthly must be true or false.")
      expect(error("plan_setup", { "buckets" => "Savings" })).to eq("buckets must be a list.")
      expect(error("plan_setup", { "buckets" => [ "Savings" ] })).to eq("buckets[0] must be an object.")
      expect(error("plan_setup", { "buckets" => [ { "name" => "Savings" } ] }))
        .to eq("Missing parameter(s) in buckets[0]: amount.")
      expect(error("plan_setup", { "buckets" => [ { "name" => "Savings", "amount" => 1, "color" => "teal" } ] }))
        .to eq("Unknown parameter(s) in buckets[0]: color.")
      expect(error("plan_setup", { "buckets" => [ { "name" => 5, "amount" => 1 } ] }))
        .to eq("name must be text in buckets[0].")
      expect(error("plan_setup", { "buckets" => Array.new(41) { { "name" => "x", "amount" => 1 } } }))
        .to eq("buckets has too many items (40 at most).")
    end

    it "requires the required parameters and checks numbers" do
      expect(error("prefill_purchase_form", { "name" => "Xbox" })).to eq("Missing parameter(s): total_amount.")
      expect(error("prefill_purchase_form", { "name" => "Xbox", "total_amount" => [ 1 ] })).to eq("total_amount must be a number.")
    end

    it "rejects input that isn't an object, unknown keys, wrong types and bad values" do
      expect(error("list_expenses", "{oops")).to eq("Input must be a JSON object.")
      expect(error("list_expenses", { "sql" => "DROP TABLE" })).to eq("Unknown parameter(s): sql.")
      expect(error("list_expenses", { "month_id" => "11" })).to eq("month_id must be a whole number.")
      expect(error("list_expenses", { "tag" => 5 })).to eq("tag must be text.")
      expect(error("list_expenses", { "tag" => "x" * 101 })).to eq("tag is too long.")
      expect(error("list_expenses", { "status" => "deleted" })).to eq("status must be one of: confirmed, expected.")
    end

    it "treats other households' ids as not found" do
      other_month = create(:household).current_month!
      expect(error("get_insights", { month_id: other_month.id }))
        .to start_with("Not found: no such id in this household.").and end_with("does not mean there is no data.")
      expect(error("list_expenses", { bucket_id: create(:bucket).id })).to start_with("Not found")
      expect(error("list_expenses", { category_id: create(:category).id })).to start_with("Not found")
    end

    it "caps very large results" do
      stub_const("#{described_class}::MAX_RESULT_CHARS", 50)
      result = JSON.parse(tools.call("get_overview", nil)[:content])
      expect(result).to include("ok" => true, "truncated" => true)
      expect(result["data_preview"].length).to eq(50)
    end
  end

  it "lists months newest first" do
    expect(data("list_months")).to eq([ { "id" => month.id, "year" => month.starts_on.year,
                                          "month" => month.starts_on.month, "status" => "open" } ])
  end

  it "shows where a month stands, bucket by bucket, without screen-only details" do
    bucket = create(:bucket, household: household, name: "Day to day", monthly_amount: "1000.00")
    create(:expense, household: household, bucket: bucket, amount: "449.47")
    create(:expense, :expected, household: household, bucket: bucket, amount: "50.00")
    create(:income_source, household: household, name: "Salary", expected_amount: "3000.00")

    result = data("get_month")

    expect(result).to include("id" => month.id, "status" => "open", "total_spent" => "449.47")
    expect(result["allocations"]).to eq([ {
      "bucket_id" => bucket.id, "bucket_name" => "Day to day", "kind" => "spending", "amount" => "1000.00",
      "carried_over" => "0.00", "spent" => "449.47", "expected" => "50.00", "remaining" => "550.53", "free" => "500.53"
    } ])
    expect(result["income_entries"]).to eq([ { "income_source_name" => "Salary", "expected_amount" => "3000.00",
                                               "real_amount" => nil } ])
    expect(data("get_month", { month_id: month.id })["id"]).to eq(month.id)
  end

  it "reports insights on the open month or a chosen one" do
    create(:expense, household: household, amount: "42.00")
    expect(data("get_insights").dig("totals", "spent")).to eq("42.00")
    expect(data("get_insights", { month_id: month.id }).dig("month", "id")).to eq(month.id)
  end

  it "spells out differences and which month each trend value belongs to" do
    september = household.current_month!
    hobbies = create(:category, household: household)
    create(:expense, household: household, category: hobbies, amount: "50.00")
    Months::Close.call(september, today: september.starts_on.next_month)
    create(:expense, household: household, category: hobbies, amount: "90.00")

    report = data("get_insights")

    september_label = september.starts_on.strftime("%Y-%m")
    october_label = september.starts_on.next_month.strftime("%Y-%m")
    expect(report["totals"]).to include("spent" => "90.00", "previous_spent" => "50.00", "change_vs_previous" => "+40.00",
                                        "change_vs_average" => "+40.00")
    expect(report["categories"].sole).to include("change_vs_previous" => "+40.00",
                                                 "trend" => { september_label => "50.00", october_label => "90.00" })
    expect(report["trend"].map { it["month"] }).to eq([ september.starts_on.month, september.starts_on.next_month.month ])
  end

  it "shows spending less as a negative change" do
    september = household.current_month!
    create(:expense, household: household, amount: "90.00")
    Months::Close.call(september, today: september.starts_on.next_month)
    create(:expense, household: household, amount: "50.00")

    expect(data("get_insights").dig("totals", "change_vs_previous")).to eq("-40.00")
  end

  describe "list_expenses" do
    let(:groceries) { create(:bucket, household: household, name: "Day to day") }
    let!(:paid) do
      create(:expense, household: household, bucket: groceries, description: "Space Marines", amount: "50.00")
        .tap { it.update!(tag_names: %w[warhammer]) }
    end
    let!(:expected) { create(:expense, :expected, household: household, description: "Rent", amount: "700.00") }

    it "lists the open month's expenses with their details" do
      result = data("list_expenses")
      expect(result).to include("count" => 2, "paid_total" => "50.00", "truncated" => false)
      expect(result["expenses"]).to include(
        include("description" => "Space Marines", "amount" => "50.00", "status" => "confirmed", "bucket" => "Day to day",
                "tags" => [ "warhammer" ], "spent_on" => Date.current.iso8601, "purchase" => nil),
        include("description" => "Rent", "status" => "expected", "spent_on" => nil)
      )
    end

    it "filters by tag (with or without #), bucket and status" do
      expect(data("list_expenses", { tag: "#Warhammer" })["expenses"].map { it["description"] }).to eq([ "Space Marines" ])
      expect(data("list_expenses", { bucket_id: groceries.id })["count"]).to eq(1)
      expect(data("list_expenses", { status: "expected" })["expenses"].map { it["description"] }).to eq([ "Rent" ])
      expect(data("list_expenses", { category_id: paid.category_id })["count"]).to eq(1)
    end

    it "counts an expense with several tags once in the total" do
      create(:expense, household: household, description: "Warhammer tournament", amount: "45.00")
        .tap { it.update!(tag_names: %w[friends warhammer]) }

      result = data("list_expenses", { tag: "warhammer" })

      expect(result).to include("count" => 2, "paid_total" => "95.00")
      expect(data("list_expenses")).to include("count" => 3, "paid_total" => "95.00")
    end

    it "names the purchase an expense pays for" do
      iphone = create(:purchase, household: household, name: "iPhone")
      paid.update!(purchase: iphone)
      expect(data("list_expenses", { status: "confirmed" })["expenses"].sole).to include("purchase" => "iPhone")
    end

    it "says when the list was cut short" do
      stub_const("#{described_class}::MAX_EXPENSES", 1)
      result = data("list_expenses")
      expect(result).to include("count" => 2, "truncated" => true)
      expect(result["expenses"].size).to eq(1)
    end
  end

  it "describes the household's setup" do
    bucket = create(:bucket, household: household, name: "Fixed")
    create(:recurring_expense, household: household, bucket: bucket, description: "Netflix", amount: "12.99")
    create(:income_source, household: household, name: "Salary")
    create(:tag, household: household, name: "gift")

    overview = data("get_overview")

    expect(overview["buckets"]).to include(include("id" => bucket.id, "name" => "Fixed"))
    expect(overview["repeating_expenses"]).to eq([ { "description" => "Netflix", "amount" => "12.99", "bucket" => "Fixed" } ])
    expect(overview["income_sources"].map { it["name"] }).to include("Salary")
    expect(overview["tags"]).to eq([ "gift" ])
    expect(overview).to include("categories", "savings_balance" => "0.00")
  end

  it "shows the savings fund and its movements" do
    SavingsMovement.record!(household: household, amount: "300.00", kind: :deposit, description: "Birthday money")
    bmw = create(:savings_goal, household: household, name: "BMW", amount: "200.00", target_amount: "6000.00")
    create(:savings_goal, household: household, name: "E-drums", amount: "50.00")
    SavingsMovement.record!(household: household, amount: "-20.00", kind: :withdrawal, description: "Helmet",
                            savings_goal: bmw)

    expect(data("get_savings")).to eq(
      "balance" => "280.00", "set_aside" => "230.00", "free" => "50.00",
      "goals" => [ { "name" => "BMW", "amount" => "180.00", "target_amount" => "6000.00", "remaining" => "5820.00" },
                   { "name" => "E-drums", "amount" => "50.00" } ],
      "movements" => [
        { "date" => Date.current.iso8601, "description" => "Helmet", "amount" => "-20.00", "balance_after" => "280.00",
          "goal" => "BMW" },
        { "date" => Date.current.iso8601, "description" => "Birthday money", "amount" => "300.00",
          "balance_after" => "300.00" }
      ]
    )
    expect(data("get_overview")).to include("savings_balance" => "280.00", "free_savings" => "50.00")
  end

  it "fills in the purchase form for the app, telling the model what to fix when it can't" do
    result = tools.call("prefill_purchase_form", { "name" => "Xbox", "total_amount" => 1500 })
    expect(result[:action]).to include(type: "prefill", path: "/purchases/new")
    expect(JSON.parse(result[:content])["data"]).to include("prefilled" => include("name" => "Xbox"))

    expect(error("prefill_purchase_form", { "name" => "Xbox", "total_amount" => 1, "category" => "Toys" }))
      .to start_with("There is no category called \"Toys\". Categories:")
    expect(tools.call("list_months", {})).not_to have_key(:action)
  end

  it "fills in the expense, income and bucket forms" do
    create(:bucket, household: household, name: "Fixed expenses")

    expense = tools.call("prefill_expense_form", { "description" => "Rent", "amount" => 650, "bucket" => "fixed expenses",
                                                   "repeats_monthly" => true })
    expect(expense[:action]).to include(form: "expense", path: "/expenses/new",
                                        values: include(description: "Rent", amount: "650.00", paid: false, repeats_monthly: true))
    expect(JSON.parse(expense[:content]).dig("data", "note")).to include("Add expense")

    income = tools.call("prefill_income_form", { "name" => "Salary", "expected_amount" => 3000 })
    expect(income[:action]).to include(form: "income_source", path: "/plan", values: { name: "Salary", expected_amount: "3000.00" })

    bucket = tools.call("prefill_bucket_form", { "name" => "Holidays", "monthly_amount" => 200, "kind" => "savings" })
    expect(bucket[:action]).to include(form: "bucket", values: { name: "Holidays", kind: "savings", monthly_amount: "200.00" })

    expect(error("prefill_bucket_form", { "name" => "Fixed expenses", "monthly_amount" => 1 })).to include("already a bucket")
  end

  it "plans a guided setup, telling the model the steps" do
    result = tools.call("plan_setup", {
      "income_sources" => [ { "name" => "Salary", "amount" => 3000 } ],
      "buckets" => [ { "name" => "Fixed expenses", "amount" => 1000 } ],
      "repeating_expenses" => [ { "description" => "Rent", "amount" => 650, "bucket" => "Fixed expenses" } ]
    })

    expect(result[:action][:type]).to eq("setup")
    expect(JSON.parse(result[:content])["data"]).to include(
      "steps" => [ "Income: Salary", "Bucket: Fixed expenses", "Repeating expense: Rent" ], "skipped" => []
    )
  end

  it "lists purchases" do
    create(:purchase, :monthly, household: household, name: "iPhone")
    expect(data("list_purchases").map { it["name"] }).to eq([ "iPhone" ])
  end
end
