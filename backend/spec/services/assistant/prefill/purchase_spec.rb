require "rails_helper"

RSpec.describe Assistant::Prefill::Purchase do
  subject(:prefill) { described_class.new(household) }

  let(:household) { create(:household) }
  let!(:savings) { create(:bucket, household: household, name: "Savings") }
  let(:shopping) { household.categories.find_by!(name: "Shopping") }
  let!(:bmw) { create(:savings_goal, household: household, name: "BMW") }

  def values(**args)
    prefill.call(**args)[:values]
  end

  it "fills in a purchase paid in parts, matching names to the household's records" do
    action = prefill.call(name: " Xbox  Series X ", total_amount: 1500, upfront_amount: "500", monthly_amount: 100.0,
                          bucket: "savings", category: " shopping ", first_payment: "this_month", note: " for me ")

    expect(action).to eq(
      type: "prefill", form: "purchase", path: "/purchases/new",
      values: { name: "Xbox Series X", total_amount: "1500.00", how: "parts", category_id: shopping.id, note: "for me",
                monthly_amount: "100.00", upfront_amount: "500.00", upfront_source: "savings", bucket_id: savings.id,
                first_payment: "this_month" }
    )
  end

  it "pays the upfront from a goal or from elsewhere" do
    expect(values(name: "x", total_amount: 10, monthly_amount: 1, upfront_amount: 5, upfront_from: "goal", goal: "bmw"))
      .to include(upfront_source: "goal:#{bmw.id}")
    expect(values(name: "x", total_amount: 10, monthly_amount: 1, upfront_amount: 5, upfront_from: "elsewhere"))
      .to include(upfront_source: "other")
  end

  it "buys outright from free savings or a goal, without monthly details" do
    expect(values(name: "E-drums", total_amount: "800,50", bucket: "Savings", first_payment: "this_month"))
      .to eq(name: "E-drums", total_amount: "800.50", how: "outright", upfront_source: "savings")
    expect(values(name: "E-drums", total_amount: 800, how: "outright", upfront_from: "goal", goal: "BMW"))
      .to include(upfront_source: "goal:#{bmw.id}")
  end

  it "fills in a purchase already being paid off, whose upfront has no source" do
    expect(values(name: "Loan", total_amount: 3000, how: "existing", upfront_amount: 2700, monthly_amount: 300))
      .to eq(name: "Loan", total_amount: "3000.00", how: "existing", monthly_amount: "300.00", upfront_amount: "2700.00")
  end

  it "explains what to fix" do
    {
      { name: " ", total_amount: 1 } => "name can't be empty.",
      { name: "x", total_amount: 0 } => "total_amount must be more than 0.",
      { name: "x", total_amount: "lots" } => "total_amount must be an amount like 1500 or 99.90.",
      { name: "x", total_amount: 1, how: "parts" } => "monthly_amount is needed when paying in parts.",
      { name: "x", total_amount: 1, how: "outright", upfront_from: "elsewhere" } => /Paying outright comes from savings/,
      { name: "x", total_amount: 1, upfront_from: "goal" } => "Say which goal with the goal parameter.",
      { name: "x", total_amount: 1, upfront_from: "goal", goal: "Moto" } => "There is no goal called \"Moto\". Goals: BMW.",
      { name: "x", total_amount: 1, category: "Toys" } => /no category called "Toys". Categories: .*Shopping/
    }.each do |args, message|
      expect { prefill.call(**args) }.to raise_error(described_class::Invalid, message)
    end
  end

  it "lists none when there is nothing to choose from" do
    household.savings_goals.each(&:archive!)
    expect { prefill.call(name: "x", total_amount: 1, upfront_from: "goal", goal: "BMW") }
      .to raise_error(described_class::Invalid, "There is no goal called \"BMW\". Goals: none.")
  end
end
