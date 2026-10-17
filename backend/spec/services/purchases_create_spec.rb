require "rails_helper"

RSpec.describe Purchases::Create do
  let(:household) { travel_to(Date.new(2026, 10, 5)) { create(:household) } }
  let(:user) { create(:user, household: household) }
  let(:bucket) { create(:bucket, household: household, name: "Savings & payments", monthly_amount: "1000.00") }
  let(:shopping) { household.categories.find_by!(name: "Shopping") }

  def create_purchase(attributes = {}, **options)
    described_class.call(household: household, user: user,
                         attributes: { name: "iPhone", category_id: shopping.id, total_amount: "1300.00" }.merge(attributes),
                         **options)
  end

  before { household.update!(savings_balance: 2000) }

  it "buys outright from savings: paid off at once, no monthly payment" do
    purchase = create_purchase({ name: "E-drum kit", total_amount: "800.00" },
                               upfront: { amount: "800.00", source: "savings" })

    expect(purchase).to be_completed
    expect(household.reload.savings_balance).to eq(1200)
    expect(purchase.recurring_expenses).to be_empty
  end

  it "finances: the full amount, the upfront already paid from savings, and a monthly payment" do
    purchase = create_purchase({ monthly_amount: "200.00", bucket_id: bucket.id },
                               upfront: { amount: "300.00", source: "savings" })

    expect(purchase).to have_attributes(total_amount: 1300, paid_amount: 300, started_on: Date.current)
    expect(purchase.remaining).to eq(1000)
    expect(purchase.purchase_payments.sole).to have_attributes(source: "savings", description: "Upfront payment")
    expect(purchase.monthly_payment).to have_attributes(amount: 200, bucket: bucket)
    expect(household.reload.savings_balance).to eq(1700)
    expect(household.current_month.expenses).to be_empty # first payment next month
  end

  it "can expect the first monthly payment this month" do
    purchase = create_purchase({ monthly_amount: "200.00", bucket_id: bucket.id }, first_payment: "this_month")
    expect(household.current_month.expenses.sole).to have_attributes(
      status: "expected", amount: 200, purchase: purchase, description: "iPhone payment"
    )
  end

  it "records what was paid before using the app for an existing purchase, defaulting the source to savings" do
    existing = create_purchase({ name: "Revolut loan", total_amount: "3000.00" }, upfront: { amount: "1200.00", source: "before_tracking" })
    expect(existing.purchase_payments.sole).to have_attributes(source: "before_tracking", amount: 1200)
    expect(household.reload.savings_balance).to eq(2000)

    defaulted = create_purchase({ name: "Watch" }, upfront: { amount: "100.00", source: "" })
    expect(defaulted.purchase_payments.sole).to be_savings
  end

  it "expects nothing this month when there is no monthly payment" do
    create_purchase(first_payment: "this_month")
    expect(household.current_month.expenses).to be_empty
  end

  it "ignores an empty upfront" do
    expect(create_purchase(upfront: { amount: "" }).purchase_payments).to be_empty
  end

  it "creates nothing when the upfront can't be paid" do
    household.update!(savings_balance: 100)
    expect { create_purchase(upfront: { amount: "300.00", source: "savings" }) }
      .to raise_error(SavingsMovement::InsufficientFunds)
    expect(Purchase.where(household: household)).to be_empty
    expect(RecurringExpense.where(household: household)).to be_empty
  end

  describe "the whole life of a financed purchase" do
    # 1250 = 300 upfront + 200 x 4 + a last payment of only 150.
    it "expects payments month after month, the last one smaller, until it is paid off" do
      purchase = create_purchase({ total_amount: "1250.00", monthly_amount: "200.00", bucket_id: bucket.id },
                                 upfront: { amount: "300.00", source: "savings" }, first_payment: "this_month")
      expected_amounts = []
      today = Date.new(2026, 11, 1)

      6.times do
        month = household.current_month
        payment = month.expenses.expected.find_by(purchase: purchase)
        break unless payment

        expected_amounts << payment.amount
        payment.confirm!(spent_on: month.starts_on)
        Months::Close.call(month, today: today)
        today = today.next_month
      end

      expect(expected_amounts).to eq([ 200, 200, 200, 200, 150 ])
      expect(purchase.reload).to have_attributes(paid_amount: 1250, completed_at: be_present)
      expect(purchase.recurring_expenses.active).to be_empty
      expect(household.current_month.expenses.where(purchase: purchase)).to be_empty
    end
  end
end
