require "rails_helper"

RSpec.describe IncomeEntry do
  let(:household) { create(:household) }
  let!(:source) { create(:income_source, household: household, expected_amount: "2000.00") }
  let(:entry) { household.current_month.income_entries.find_by!(income_source: source) }

  it { is_expected.to belong_to(:month) }
  it { is_expected.to belong_to(:income_source) }

  it "rejects negative amounts" do
    entry.real_amount = "-1"
    entry.expected_amount = "-1"
    expect(entry).not_to be_valid
    expect(entry.errors.attribute_names).to include(:real_amount, :expected_amount)
  end

  it "allows real_amount to be empty (not received yet)" do
    entry.real_amount = nil
    expect(entry).to be_valid
  end

  it "is unique per month and source" do
    expect(build(:income_entry, month: household.current_month, income_source: source)).not_to be_valid
  end

  it "rejects a source from another household" do
    foreign = build(:income_entry, month: household.current_month, income_source: create(:income_source))
    expect(foreign).not_to be_valid
    expect(foreign.errors[:income_source]).to include("must belong to the same household as the month")
  end

  it "cannot be changed once the month is closed" do
    entry = self.entry
    entry.month.update!(status: :closed)
    expect(entry.reload.update(real_amount: "1.00")).to be(false)
    expect(entry.errors[:month]).to include("is closed and can no longer be changed")
  end

  it "reports a missing month instead of crashing" do
    entry.month = nil
    expect(entry).not_to be_valid
    expect(entry.errors[:month]).to include("must exist")
  end

  describe "#difference" do
    it "is nil until money is received" do
      expect(entry).not_to be_received
      expect(entry.difference).to be_nil
    end

    it "is real minus expected" do
      entry.real_amount = "1850.50"
      expect(entry).to be_received
      expect(entry.difference).to eq(BigDecimal("-149.50"))
    end

    it "treats zero as received" do
      entry.real_amount = 0
      expect(entry).to be_received
      expect(entry.difference).to eq(-2000)
    end
  end
end
