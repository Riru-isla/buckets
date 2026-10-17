require "rails_helper"

RSpec.describe SavingsMovement do
  let(:household) { create(:household) }

  def record(amount, kind: :deposit, **options)
    described_class.record!(household: household, amount: amount, kind: kind, description: "Test", **options)
  end

  it { is_expected.to belong_to(:household) }
  it { is_expected.to belong_to(:month).optional }
  it { is_expected.to belong_to(:bucket).optional }
  it { is_expected.to belong_to(:created_by).class_name("User").optional }

  it "defines the kinds of movement" do
    expect(described_class.kinds.keys)
      .to eq(%w[month_leftover overspending_cover deposit withdrawal purchase_payment])
  end

  describe ".record!" do
    it "updates the stored balance and remembers the balance after each movement" do
      record("500.00")
      record("-120.50", kind: :withdrawal)
      record("0.50")

      expect(household.reload.savings_balance).to eq(BigDecimal("380.00"))
      expect(household.savings_movements.order(:id).pluck(:amount, :balance_after))
        .to eq([ [ 500, 500 ], [ BigDecimal("-120.50"), BigDecimal("379.50") ], [ BigDecimal("0.50"), 380 ] ])
    end

    it "defaults the date to today and squishes the description" do
      movement = described_class.record!(household: household, amount: "1", kind: :deposit, description: "  Birthday   gift ")
      expect(movement).to have_attributes(occurred_on: Date.current, description: "Birthday gift")
    end

    it "keeps links to the month, bucket and user" do
      bucket = create(:bucket, household: household)
      user = create(:user, household: household)
      movement = record("10", kind: :month_leftover, month: household.current_month, bucket: bucket, created_by: user)
      expect(movement.reload).to have_attributes(month: household.current_month, bucket: bucket, created_by: user)
    end

    it "refuses to take the fund below zero, changing nothing" do
      record("100.00")
      expect { record("-100.01", kind: :withdrawal) }
        .to raise_error(described_class::InsufficientFunds, "Your savings fund has 100.00, not enough for 100.01")

      expect(household.reload.savings_balance).to eq(100)
      expect(household.savings_movements.count).to eq(1)
    end

    it "validates before touching the balance" do
      expect { record("0") }.to raise_error(ActiveRecord::RecordInvalid, /Amount must be other than 0/)
      expect { record("abc") }.to raise_error(ActiveRecord::RecordInvalid)
      expect { record("5", kind: :magic) }.to raise_error(ActiveRecord::RecordInvalid)
      expect { described_class.record!(household: household, amount: "5", kind: :deposit, description: "") }
        .to raise_error(ActiveRecord::RecordInvalid, /Description can't be blank/)
      expect(household.reload.savings_balance).to eq(0)
    end

    it "uses the latest balance from the database, not a stale copy" do
      stale = Household.find(household.id)
      record("100.00")
      described_class.record!(household: stale, amount: "50", kind: :deposit, description: "Second")
      expect(household.reload.savings_balance).to eq(150)
    end
  end

  it "is append-only" do
    movement = record("10")
    expect { movement.update!(description: "Changed") }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { movement.destroy! }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end

  it ".newest_first orders by date, then by creation" do
    old = record("1", occurred_on: 3.days.ago.to_date)
    first_today = record("2")
    second_today = record("3")
    expect(household.savings_movements.newest_first).to eq([ second_today, first_today, old ])
  end
end
