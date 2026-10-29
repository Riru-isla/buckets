require "rails_helper"

RSpec.describe "/api/v1/purchases" do
  let(:household) { travel_to(Date.new(2026, 10, 5)) { create(:household) } }
  let(:user) { create(:user, household: household) }
  let(:headers) { auth_headers(user) }
  let(:bucket) { create(:bucket, household: household, name: "Savings & payments", color: "teal") }
  let(:shopping) { household.categories.find_by!(name: "Shopping") }

  def create_iphone(**overrides)
    Purchases::Create.call(
      household: household, user: user,
      # A fixed start: the upfront payment is dated with it, and tests compare dates.
      attributes: { name: "iPhone", category_id: shopping.id, total_amount: "1300.00", started_on: Date.new(2026, 10, 5),
                    monthly_amount: "200.00", bucket_id: bucket.id }.merge(overrides),
      upfront: { amount: "300.00", source: "before_tracking" }
    )
  end

  describe "GET /" do
    it "lists purchases being paid first, counting this month's paid payments" do
      done = create(:purchase, household: household, name: "E-drum kit", total_amount: "800", paid_amount: "800",
                               completed_at: Time.current)
      iphone = create_iphone
      create(:expense, household: household, bucket: bucket, category: shopping, purchase: iphone, amount: "200.00")
      create(:purchase, name: "Not mine")

      get "/api/v1/purchases", headers: headers

      expect(json["purchases"].map { it["name"] }).to eq([ "iPhone", "E-drum kit" ])
      expect(json["purchases"].first).to include(
        "total_amount" => "1300.00", "paid_amount" => "500.00", "remaining" => "800.00", "monthly_amount" => "200.00",
        "bucket_name" => "Savings & payments", "bucket_color" => "teal", "category_name" => "Shopping",
        "paid_off" => false, "payments_left" => 4, "last_payment_month" => "2027-02-01"
      )
      expect(json["purchases"].last).to include("id" => done.id, "paid_off" => true, "payments_left" => nil,
                                                "monthly_amount" => nil, "bucket_name" => nil)
    end
  end

  describe "GET /:id" do
    it "shows every payment, newest first" do
      iphone = create_iphone
      create(:expense, :expected, household: household, bucket: bucket, category: shopping, purchase: iphone,
                                  amount: "200.00", description: "iPhone payment")

      get "/api/v1/purchases/#{iphone.id}", headers: headers

      payments = json.dig("purchase", "payments")
      expect(payments.map { it.slice("kind", "status", "amount") }).to eq([
        { "kind" => "bucket", "status" => "expected", "amount" => "200.00" },
        { "kind" => "before_tracking", "status" => "paid", "amount" => "300.00" }
      ])
      expect(payments.first).to include("date" => "2026-10-01", "bucket_name" => "Savings & payments")

      iphone.expenses.sole.confirm!(spent_on: Date.new(2026, 10, 20))
      get "/api/v1/purchases/#{iphone.id}", headers: headers
      expect(json.dig("purchase", "payments").first).to include("status" => "paid", "date" => "2026-10-20")

      get "/api/v1/expenses/#{iphone.expenses.sole.id}", headers: headers
      expect(json["expense"]).to include("purchase_id" => iphone.id, "purchase_name" => "iPhone")
    end

    it "returns 404 for another household's purchase" do
      get "/api/v1/purchases/#{create(:purchase).id}", headers: headers
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST /" do
    it "creates a financed purchase with its upfront and first payment" do
      household.update!(savings_balance: 500)
      post "/api/v1/purchases", params: {
        name: "iPhone", category_id: shopping.id, total_amount: "1300.00", monthly_amount: "200.00",
        bucket_id: bucket.id, upfront: { amount: "300.00", source: "savings" }, first_payment: "this_month"
      }, headers: headers, as: :json

      expect(response).to have_http_status(:created)
      expect(json["purchase"]).to include("paid_amount" => "300.00", "remaining" => "1000.00", "payments_left" => 5)
      expect(json.dig("purchase", "payments").map { it["kind"] }).to eq(%w[bucket savings])
      expect(household.reload.savings_balance).to eq(200)
    end

    it "can pay the upfront from a savings goal" do
      household.update!(savings_balance: 500)
      goal = create(:savings_goal, household: household, name: "Phone", amount: "400.00")

      post "/api/v1/purchases", params: {
        name: "iPhone", category_id: shopping.id, total_amount: "1300.00", monthly_amount: "200.00", bucket_id: bucket.id,
        upfront: { amount: "300.00", source: "savings", savings_goal_id: goal.id }
      }, headers: headers, as: :json

      expect(response).to have_http_status(:created)
      expect(goal.reload.amount).to eq(100)
      expect(household.savings_movements.sole).to have_attributes(savings_goal: goal, amount: -300)
    end

    it "explains validation errors and missing savings" do
      post "/api/v1/purchases", params: { name: "", total_amount: "0" }, headers: headers, as: :json
      expect(json.dig("error", "details")).to include("name", "total_amount", "category")

      post "/api/v1/purchases", params: { name: "Bike", category_id: shopping.id, total_amount: "5000",
                                          upfront: { amount: "1000", source: "savings" } }, headers: headers, as: :json
      expect(json.dig("error", "code")).to eq("insufficient_funds")
    end
  end

  describe "PATCH /:id (note)" do
    it "writes, changes and clears the note, leaving the plan alone" do
      iphone = create_iphone
      note = "Price 1.200 €; the loan adds 100 € in fees.\nPaid off in December."

      patch "/api/v1/purchases/#{iphone.id}", params: { note: "  #{note}  " }, headers: headers, as: :json
      expect(json["purchase"]).to include("note" => note, "monthly_amount" => "200.00", "payments_left" => 5)

      patch "/api/v1/purchases/#{iphone.id}", params: { note: "   " }, headers: headers, as: :json
      expect(json.dig("purchase", "note")).to be_nil

      patch "/api/v1/purchases/#{iphone.id}", params: { note: "x" * 501 }, headers: headers, as: :json
      expect(json.dig("error", "details")).to include("note")
    end
  end

  describe "PATCH /:id" do
    it "changes the plan and its monthly payment" do
      iphone = create_iphone
      patch "/api/v1/purchases/#{iphone.id}", params: { name: "iPhone 17", monthly_amount: "250.00" },
                                              headers: headers, as: :json

      expect(json["purchase"]).to include("name" => "iPhone 17", "monthly_amount" => "250.00", "payments_left" => 4)
      expect(iphone.monthly_payment.reload).to have_attributes(amount: 250, description: "iPhone 17 payment")
    end

    it "stops the monthly payment when it is cleared" do
      iphone = create_iphone
      patch "/api/v1/purchases/#{iphone.id}", params: { monthly_amount: nil }, headers: headers, as: :json
      expect(json["purchase"]).to include("monthly_amount" => nil, "payments_left" => nil)
      expect(iphone.recurring_expenses.active).to be_empty
    end
  end

  describe "DELETE /:id" do
    it "deletes a purchase with nothing paid yet, with its monthly payment" do
      purchase = Purchases::Create.call(household: household, user: user,
                                        attributes: { name: "Mistake", category_id: shopping.id, total_amount: "10",
                                                      monthly_amount: "5", bucket_id: bucket.id })
      delete "/api/v1/purchases/#{purchase.id}", headers: headers

      expect(response).to have_http_status(:no_content)
      expect(Purchase.exists?(purchase.id)).to be(false)
      expect(RecurringExpense.where(household: household)).to be_empty
    end

    it "keeps purchases with payments for the history" do
      iphone = create_iphone
      delete "/api/v1/purchases/#{iphone.id}", headers: headers
      expect(json.dig("error", "code")).to eq("has_payments")

      plain = create(:purchase, household: household)
      create(:expense, :expected, household: household, purchase: plain)
      delete "/api/v1/purchases/#{plain.id}", headers: headers
      expect(json.dig("error", "code")).to eq("has_payments")
    end
  end

  describe "POST /:id/payments" do
    it "pays extra from savings" do
      household.update!(savings_balance: 400)
      iphone = create_iphone

      post "/api/v1/purchases/#{iphone.id}/payments", params: { amount: "300.00" }, headers: headers, as: :json

      expect(response).to have_http_status(:created)
      expect(json["purchase"]).to include("paid_amount" => "600.00", "payments_left" => 4)
      expect(household.reload.savings_balance).to eq(100)
    end

    it "can pay from a savings goal, but not someone else's" do
      iphone = create_iphone
      household.update!(savings_balance: 300)
      goal = create(:savings_goal, household: household, amount: "300.00")

      post "/api/v1/purchases/#{iphone.id}/payments", params: { amount: "300.00", savings_goal_id: goal.id },
                                                      headers: headers, as: :json
      expect(response).to have_http_status(:created)
      expect(goal.reload.amount).to eq(0)

      post "/api/v1/purchases/#{iphone.id}/payments", params: { amount: "1", savings_goal_id: create(:savings_goal).id },
                                                      headers: headers, as: :json
      expect(response).to have_http_status(:not_found)
    end

    it "accepts other sources, dates and descriptions, and refuses overpaying" do
      iphone = create_iphone
      post "/api/v1/purchases/#{iphone.id}/payments",
           params: { amount: "100", source: "other", paid_on: "2026-10-10", description: "Bonus" }, headers: headers, as: :json
      bonus = json.dig("purchase", "payments").find { it["kind"] == "other" }
      expect(bonus).to include("date" => "2026-10-10", "description" => "Bonus")

      post "/api/v1/purchases/#{iphone.id}/payments", params: { amount: "5000", source: "other" }, headers: headers, as: :json
      expect(json.dig("error", "code")).to eq("validation_failed")
    end

    it "explains when savings are short" do
      iphone = create_iphone
      post "/api/v1/purchases/#{iphone.id}/payments", params: { amount: "300" }, headers: headers, as: :json
      expect(json.dig("error", "code")).to eq("insufficient_funds")
    end
  end

  describe "GET /:id/simulation" do
    it "shows what an extra payment now would change, saving nothing" do
      iphone = create_iphone

      get "/api/v1/purchases/#{iphone.id}/simulation", params: { extra: "300" }, headers: headers

      expect(json).to eq(
        "extra" => "300.00", "remaining_after" => "700.00", "payments_left" => 5, "payments_left_after" => 4,
        "months_saved" => 1, "last_payment_month" => "2027-03-01", "last_payment_month_after" => "2027-02-01"
      )
      expect(iphone.reload.paid_amount).to eq(300)
    end

    it "handles purchases without a monthly payment" do
      purchase = create(:purchase, household: household, total_amount: "500")
      get "/api/v1/purchases/#{purchase.id}/simulation", params: { extra: "800" }, headers: headers
      expect(json).to include("payments_left" => nil, "payments_left_after" => 0, "months_saved" => nil,
                              "remaining_after" => "0.00")
    end

    it "requires a positive amount" do
      iphone = create_iphone
      [ "0", "abc", nil ].each do |extra|
        get "/api/v1/purchases/#{iphone.id}/simulation", params: { extra: extra }, headers: headers
        expect(json.dig("error", "code")).to eq("invalid_amount")
      end
    end
  end
end
