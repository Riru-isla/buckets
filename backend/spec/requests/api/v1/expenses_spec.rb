require "rails_helper"

RSpec.describe "/api/v1/expenses" do
  let(:household) { create(:household) }
  let(:user) { create(:user, household: household, display_name: "Alex") }
  let(:headers) { auth_headers(user) }
  let(:day_to_day) { create(:bucket, household: household, name: "Day to day", monthly_amount: "1000.00") }
  let(:fixed) { create(:bucket, household: household, name: "Fixed", monthly_amount: "1000.00") }
  let(:groceries) { household.categories.find_by!(name: "Groceries") }
  let(:hobbies) { household.categories.find_by!(name: "Hobbies") }

  describe "POST /" do
    let(:params) do
      { bucket_id: day_to_day.id, category_id: hobbies.id, description: "Games Workshop", amount: "45,50".tr(",", "."),
        tags: [ "Warhammer", "gift" ], note: "Birthday present" }
    end

    it "adds a confirmed expense to the open month" do
      travel_to Date.new(2026, 10, 16) do
        post "/api/v1/expenses", params: params, headers: headers, as: :json
      end

      expect(response).to have_http_status(:created)
      expect(json["expense"]).to include(
        "bucket_name" => "Day to day", "bucket_color" => day_to_day.color, "category_name" => "Hobbies", "description" => "Games Workshop",
        "amount" => "45.50", "status" => "confirmed", "spent_on" => "2026-10-16", "tags" => %w[gift warhammer],
        "note" => "Birthday present", "repeats_monthly" => false, "recurring_expense_id" => nil,
        "created_by" => "Alex", "month_id" => household.current_month.id
      )
    end

    it "can repeat monthly" do
      post "/api/v1/expenses", params: params.merge(repeats_monthly: true), headers: headers, as: :json
      expect(json["expense"]).to include("repeats_monthly" => true)
      expect(household.recurring_expenses.sole.description).to eq("Games Workshop")
    end

    it "can be added as expected (not paid yet)" do
      post "/api/v1/expenses", params: params.merge(status: "expected"), headers: headers, as: :json
      expect(json["expense"]).to include("status" => "expected", "spent_on" => nil)
    end

    it "returns validation errors" do
      post "/api/v1/expenses", params: { description: "", amount: "0" }, headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to include("description", "amount", "bucket", "category")
    end

    it "rejects another household's bucket or category" do
      post "/api/v1/expenses", params: params.merge(bucket_id: create(:bucket).id, category_id: create(:category).id),
                               headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to include("bucket", "category")
    end

    it "ignores household_id and month_id from the client" do
      other = create(:household)
      post "/api/v1/expenses", params: params.merge(household_id: other.id, month_id: other.current_month.id),
                               headers: headers, as: :json
      expect(Expense.find(json.dig("expense", "id"))).to have_attributes(household: household,
                                                                         month: household.current_month)
    end
  end

  describe "GET /" do
    let!(:wh) do
      create(:expense, household: household, bucket: day_to_day, category: hobbies, description: "Paints",
                       spent_on: 2.days.ago, tag_names: %w[warhammer])
    end
    let!(:food) { create(:expense, household: household, bucket: day_to_day, category: groceries, description: "Mercadona") }
    let!(:rent) { create(:expense, :expected, household: household, bucket: fixed, category: groceries, description: "Rent") }

    before { create(:expense, description: "Not mine") }

    it "lists the open month's expenses, expected first then newest" do
      get "/api/v1/expenses", headers: headers
      expect(json["month_id"]).to eq(household.current_month.id)
      expect(json["expenses"].map { it["description"] }).to eq(%w[Rent Mercadona Paints])
    end

    it "filters by bucket, category, status and tag" do
      get "/api/v1/expenses", params: { bucket_id: fixed.id }, headers: headers
      expect(json["expenses"].map { it["description"] }).to eq(%w[Rent])

      get "/api/v1/expenses", params: { category_id: hobbies.id }, headers: headers
      expect(json["expenses"].map { it["description"] }).to eq(%w[Paints])

      get "/api/v1/expenses", params: { status: "confirmed" }, headers: headers
      expect(json["expenses"].map { it["description"] }).to eq(%w[Mercadona Paints])

      get "/api/v1/expenses", params: { tag: "#Warhammer" }, headers: headers
      expect(json["expenses"].map { it["description"] }).to eq(%w[Paints])
    end

    it "shows another month of the household, but not of others" do
      past = create(:month, household: household, starts_on: household.current_month.starts_on.prev_month)
      get "/api/v1/expenses", params: { month_id: past.id }, headers: headers
      expect(json["expenses"]).to eq([])

      get "/api/v1/expenses", params: { month_id: create(:household).current_month.id }, headers: headers
      expect(response).to have_http_status(:not_found)
    end

    it "shows a single expense" do
      get "/api/v1/expenses/#{wh.id}", headers: headers
      expect(json.dig("expense", "tags")).to eq(%w[warhammer])
    end
  end

  describe "PATCH /:id" do
    let(:expense) { create(:expense, household: household, bucket: day_to_day, category: groceries, tag_names: %w[a]) }

    it "moves the expense and replaces its tags" do
      patch "/api/v1/expenses/#{expense.id}", params: { bucket_id: fixed.id, category_id: hobbies.id, tags: "b, c" },
                                              headers: headers, as: :json
      expect(json["expense"]).to include("bucket_id" => fixed.id, "category_name" => "Hobbies", "tags" => %w[b c])
    end

    it "keeps tags when they are not sent" do
      patch "/api/v1/expenses/#{expense.id}", params: { amount: "12.00" }, headers: headers, as: :json
      expect(json["expense"]).to include("amount" => "12.00", "tags" => %w[a])
    end

    it "turns repeating on and off" do
      patch "/api/v1/expenses/#{expense.id}", params: { repeats_monthly: true }, headers: headers, as: :json
      expect(json.dig("expense", "repeats_monthly")).to be(true)

      patch "/api/v1/expenses/#{expense.id}", params: { repeats_monthly: false }, headers: headers, as: :json
      expect(json.dig("expense", "repeats_monthly")).to be(false)
      expect(household.recurring_expenses.active).to be_empty
    end

    it "leaves repeating alone when the flag isn't sent" do
      expense.update_repeating!(true)
      patch "/api/v1/expenses/#{expense.id}", params: { amount: "3.00" }, headers: headers, as: :json
      expect(json.dig("expense", "repeats_monthly")).to be(true)
    end

    it "rolls back the edit when repeating can't be set up" do
      allow(RecurringExpense).to receive(:new).and_wrap_original do |original, *args, **kwargs|
        original.call(*args, **kwargs).tap { |r| r.amount = 0 }
      end
      patch "/api/v1/expenses/#{expense.id}", params: { amount: "3.00", repeats_monthly: true },
                                              headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(expense.reload.amount).to eq(25)
    end

    it "rejects changes in a closed month" do
      expense.month.update!(status: :closed)
      patch "/api/v1/expenses/#{expense.id}", params: { amount: "1.00" }, headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 404 for another household's expense" do
      patch "/api/v1/expenses/#{create(:expense).id}", params: { amount: "1.00" }, headers: headers, as: :json
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST /:id/confirm" do
    let(:netflix) { create(:expense, :expected, household: household, bucket: fixed, amount: "10.00") }

    it "marks an expected expense as paid" do
      travel_to Date.new(2026, 10, 16) do
        post "/api/v1/expenses/#{netflix.id}/confirm", headers: headers, as: :json
      end
      expect(json["expense"]).to include("status" => "confirmed", "amount" => "10.00", "spent_on" => "2026-10-16")
    end

    it "records a different amount and date" do
      post "/api/v1/expenses/#{netflix.id}/confirm", params: { amount: "12.99", spent_on: "2026-10-05" },
                                                     headers: headers, as: :json
      expect(json["expense"]).to include("amount" => "12.99", "spent_on" => "2026-10-05")
    end

    it "rejects invalid amounts" do
      post "/api/v1/expenses/#{netflix.id}/confirm", params: { amount: "-1" }, headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "DELETE /:id" do
    let!(:expense) { create(:expense, household: household, bucket: day_to_day) }

    it "deletes an expense in the open month" do
      expect { delete "/api/v1/expenses/#{expense.id}", headers: headers }.to change(Expense, :count).by(-1)
      expect(response).to have_http_status(:no_content)
    end

    it "refuses in a closed month" do
      expense.month.update!(status: :closed)
      expect { delete "/api/v1/expenses/#{expense.id}", headers: headers }.not_to change(Expense, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to include("month")
    end

    it "returns 404 for another household's expense" do
      other = create(:expense)
      delete "/api/v1/expenses/#{other.id}", headers: headers
      expect(response).to have_http_status(:not_found)
      expect(Expense.exists?(other.id)).to be(true)
    end
  end

  describe "GET /suggestion" do
    it "suggests the bucket, category and tags used last time" do
      create(:expense, household: household, bucket: day_to_day, category: groceries, description: "Mercadona",
                       tag_names: %w[food])

      get "/api/v1/expenses/suggestion", params: { description: "mercadona" }, headers: headers

      expect(json["suggestion"]).to eq("bucket_id" => day_to_day.id, "category_id" => groceries.id, "tags" => %w[food])
    end

    it "returns null when there is nothing to suggest, including other households' expenses" do
      create(:expense, description: "Mercadona")
      get "/api/v1/expenses/suggestion", params: { description: "Mercadona" }, headers: headers
      expect(json["suggestion"]).to be_nil
    end
  end
end
