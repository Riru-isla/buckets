# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_11_12_120000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "bucket_allocations", force: :cascade do |t|
    t.bigint "month_id", null: false
    t.bigint "bucket_id", null: false
    t.decimal "amount", precision: 12, scale: 2, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "carried_over", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "leftover_amount", precision: 12, scale: 2
    t.string "leftover_action"
    t.bigint "leftover_target_bucket_id"
    t.index ["bucket_id"], name: "index_bucket_allocations_on_bucket_id"
    t.index ["leftover_target_bucket_id"], name: "index_bucket_allocations_on_leftover_target_bucket_id"
    t.index ["month_id", "bucket_id"], name: "index_bucket_allocations_on_month_id_and_bucket_id", unique: true
    t.index ["month_id"], name: "index_bucket_allocations_on_month_id"
    t.check_constraint "amount >= 0::numeric", name: "bucket_allocations_amount_non_negative"
  end

  create_table "buckets", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "name", null: false
    t.integer "kind", default: 0, null: false
    t.decimal "monthly_amount", precision: 12, scale: 2, default: "0.0", null: false
    t.integer "position", default: 0, null: false
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "color", null: false
    t.boolean "for_receipts", default: false, null: false
    t.index "household_id, lower((name)::text)", name: "index_buckets_unique_active_name", unique: true, where: "(archived_at IS NULL)"
    t.index ["household_id"], name: "index_buckets_on_household_id"
    t.index ["household_id"], name: "index_buckets_one_for_receipts", unique: true, where: "(for_receipts AND (archived_at IS NULL))"
    t.check_constraint "monthly_amount >= 0::numeric", name: "buckets_monthly_amount_non_negative"
  end

  create_table "categories", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "household_id, lower((name)::text)", name: "index_categories_unique_active_name", unique: true, where: "(archived_at IS NULL)"
    t.index ["household_id"], name: "index_categories_on_household_id"
  end

  create_table "expense_tags", force: :cascade do |t|
    t.bigint "expense_id", null: false
    t.bigint "tag_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expense_id", "tag_id"], name: "index_expense_tags_on_expense_id_and_tag_id", unique: true
    t.index ["expense_id"], name: "index_expense_tags_on_expense_id"
    t.index ["tag_id"], name: "index_expense_tags_on_tag_id"
  end

  create_table "expenses", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "month_id", null: false
    t.bigint "bucket_id", null: false
    t.bigint "category_id", null: false
    t.bigint "recurring_expense_id"
    t.bigint "created_by_id"
    t.string "description", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.integer "status", default: 1, null: false
    t.date "spent_on"
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "purchase_id"
    t.index "household_id, lower((description)::text)", name: "index_expenses_on_household_description"
    t.index ["bucket_id"], name: "index_expenses_on_bucket_id"
    t.index ["category_id"], name: "index_expenses_on_category_id"
    t.index ["created_by_id"], name: "index_expenses_on_created_by_id"
    t.index ["household_id"], name: "index_expenses_on_household_id"
    t.index ["month_id", "bucket_id", "status"], name: "index_expenses_on_month_id_and_bucket_id_and_status"
    t.index ["month_id"], name: "index_expenses_on_month_id"
    t.index ["purchase_id"], name: "index_expenses_on_purchase_id"
    t.index ["recurring_expense_id"], name: "index_expenses_on_recurring_expense_id"
    t.check_constraint "amount > 0::numeric", name: "expenses_amount_positive"
    t.check_constraint "status = 0 OR spent_on IS NOT NULL", name: "expenses_confirmed_have_date"
  end

  create_table "households", force: :cascade do |t|
    t.string "name", null: false
    t.string "invite_code", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "savings_balance", precision: 12, scale: 2, default: "0.0", null: false
    t.index ["invite_code"], name: "index_households_on_invite_code", unique: true
    t.check_constraint "savings_balance >= 0::numeric", name: "households_savings_balance_non_negative"
  end

  create_table "income_entries", force: :cascade do |t|
    t.bigint "month_id", null: false
    t.bigint "income_source_id", null: false
    t.decimal "expected_amount", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "real_amount", precision: 12, scale: 2
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["income_source_id"], name: "index_income_entries_on_income_source_id"
    t.index ["month_id", "income_source_id"], name: "index_income_entries_on_month_id_and_income_source_id", unique: true
    t.index ["month_id"], name: "index_income_entries_on_month_id"
    t.check_constraint "expected_amount >= 0::numeric", name: "income_entries_expected_amount_non_negative"
    t.check_constraint "real_amount >= 0::numeric", name: "income_entries_real_amount_non_negative"
  end

  create_table "income_sources", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "name", null: false
    t.decimal "expected_amount", precision: 12, scale: 2, default: "0.0", null: false
    t.integer "position", default: 0, null: false
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "household_id, lower((name)::text)", name: "index_income_sources_unique_active_name", unique: true, where: "(archived_at IS NULL)"
    t.index ["household_id"], name: "index_income_sources_on_household_id"
    t.check_constraint "expected_amount >= 0::numeric", name: "income_sources_expected_amount_non_negative"
  end

  create_table "llm_calls", force: :cascade do |t|
    t.bigint "household_id"
    t.string "task", null: false
    t.string "provider", null: false
    t.string "model"
    t.integer "status", null: false
    t.integer "latency_ms", null: false
    t.integer "input_tokens"
    t.integer "output_tokens"
    t.string "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["household_id"], name: "index_llm_calls_on_household_id"
    t.index ["provider", "created_at"], name: "index_llm_calls_on_provider_and_created_at"
  end

  create_table "months", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.date "starts_on", null: false
    t.integer "status", default: 0, null: false
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.date "opened_on", null: false
    t.index ["household_id", "starts_on"], name: "index_months_on_household_id_and_starts_on", unique: true
    t.index ["household_id"], name: "index_months_on_household_id"
    t.index ["household_id"], name: "index_months_one_open_per_household", unique: true, where: "(status = 0)"
    t.check_constraint "EXTRACT(day FROM starts_on) = 1::numeric", name: "months_starts_on_first_day"
  end

  create_table "purchase_payments", force: :cascade do |t|
    t.bigint "purchase_id", null: false
    t.integer "source", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.date "paid_on", null: false
    t.string "description", null: false
    t.bigint "savings_movement_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["purchase_id"], name: "index_purchase_payments_on_purchase_id"
    t.index ["savings_movement_id"], name: "index_purchase_payments_on_savings_movement_id"
    t.check_constraint "amount > 0::numeric", name: "purchase_payments_amount_positive"
  end

  create_table "purchases", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "category_id", null: false
    t.string "name", null: false
    t.decimal "total_amount", precision: 12, scale: 2, null: false
    t.decimal "paid_amount", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "monthly_amount", precision: 12, scale: 2
    t.bigint "bucket_id"
    t.date "started_on", null: false
    t.datetime "completed_at"
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["bucket_id"], name: "index_purchases_on_bucket_id"
    t.index ["category_id"], name: "index_purchases_on_category_id"
    t.index ["household_id"], name: "index_purchases_on_household_id"
    t.check_constraint "monthly_amount IS NULL OR monthly_amount > 0::numeric", name: "purchases_monthly_positive"
    t.check_constraint "paid_amount >= 0::numeric", name: "purchases_paid_non_negative"
    t.check_constraint "total_amount > 0::numeric", name: "purchases_total_positive"
  end

  create_table "receipts", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "created_by_id"
    t.integer "status", default: 0, null: false
    t.jsonb "proposal"
    t.string "provider"
    t.string "model"
    t.string "error"
    t.bigint "expense_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "rejected_at"
    t.index ["created_by_id"], name: "index_receipts_on_created_by_id"
    t.index ["expense_id"], name: "index_receipts_on_expense_id"
    t.index ["household_id", "status"], name: "index_receipts_on_household_id_and_status"
    t.index ["household_id"], name: "index_receipts_on_household_id"
  end

  create_table "recurring_expenses", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.bigint "bucket_id", null: false
    t.bigint "category_id", null: false
    t.string "description", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.string "tag_names", default: [], null: false, array: true
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "purchase_id"
    t.index ["bucket_id"], name: "index_recurring_expenses_on_bucket_id"
    t.index ["category_id"], name: "index_recurring_expenses_on_category_id"
    t.index ["household_id"], name: "index_recurring_expenses_on_household_id"
    t.index ["purchase_id"], name: "index_recurring_expenses_on_purchase_id"
    t.check_constraint "amount > 0::numeric", name: "recurring_expenses_amount_positive"
  end

  create_table "refresh_tokens", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "token_digest", null: false
    t.datetime "expires_at", null: false
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token_digest"], name: "index_refresh_tokens_on_token_digest", unique: true
    t.index ["user_id"], name: "index_refresh_tokens_on_user_id"
  end

  create_table "savings_goals", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "name", null: false
    t.decimal "amount", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "target_amount", precision: 12, scale: 2
    t.integer "position", default: 0, null: false
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["household_id"], name: "index_savings_goals_on_household_id"
    t.check_constraint "amount >= 0::numeric", name: "savings_goals_amount_non_negative"
    t.check_constraint "target_amount IS NULL OR target_amount > 0::numeric", name: "savings_goals_target_positive"
  end

  create_table "savings_movements", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.integer "kind", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.decimal "balance_after", precision: 12, scale: 2, null: false
    t.string "description", null: false
    t.date "occurred_on", null: false
    t.bigint "month_id"
    t.bigint "bucket_id"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "savings_goal_id"
    t.index ["bucket_id"], name: "index_savings_movements_on_bucket_id"
    t.index ["created_by_id"], name: "index_savings_movements_on_created_by_id"
    t.index ["household_id", "occurred_on", "id"], name: "index_savings_movements_on_household_id_and_occurred_on_and_id"
    t.index ["household_id"], name: "index_savings_movements_on_household_id"
    t.index ["month_id"], name: "index_savings_movements_on_month_id"
    t.index ["savings_goal_id"], name: "index_savings_movements_on_savings_goal_id"
    t.check_constraint "amount <> 0::numeric", name: "savings_movements_amount_not_zero"
  end

  create_table "tags", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["household_id", "name"], name: "index_tags_on_household_id_and_name", unique: true
    t.index ["household_id"], name: "index_tags_on_household_id"
  end

  create_table "users", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.string "email", null: false
    t.string "password_digest", null: false
    t.string "display_name", null: false
    t.string "currency_symbol", default: "€", null: false
    t.integer "role", default: 1, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "lower((email)::text)", name: "index_users_on_lower_email", unique: true
    t.index ["household_id"], name: "index_users_on_household_id"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "bucket_allocations", "buckets"
  add_foreign_key "bucket_allocations", "buckets", column: "leftover_target_bucket_id"
  add_foreign_key "bucket_allocations", "months"
  add_foreign_key "buckets", "households"
  add_foreign_key "categories", "households"
  add_foreign_key "expense_tags", "expenses", on_delete: :cascade
  add_foreign_key "expense_tags", "tags"
  add_foreign_key "expenses", "buckets"
  add_foreign_key "expenses", "categories"
  add_foreign_key "expenses", "households"
  add_foreign_key "expenses", "months"
  add_foreign_key "expenses", "purchases"
  add_foreign_key "expenses", "recurring_expenses"
  add_foreign_key "expenses", "users", column: "created_by_id"
  add_foreign_key "income_entries", "income_sources"
  add_foreign_key "income_entries", "months"
  add_foreign_key "income_sources", "households"
  add_foreign_key "llm_calls", "households"
  add_foreign_key "months", "households"
  add_foreign_key "purchase_payments", "purchases"
  add_foreign_key "purchase_payments", "savings_movements"
  add_foreign_key "purchases", "buckets"
  add_foreign_key "purchases", "categories"
  add_foreign_key "purchases", "households"
  add_foreign_key "receipts", "expenses"
  add_foreign_key "receipts", "households"
  add_foreign_key "receipts", "users", column: "created_by_id"
  add_foreign_key "recurring_expenses", "buckets"
  add_foreign_key "recurring_expenses", "categories"
  add_foreign_key "recurring_expenses", "households"
  add_foreign_key "recurring_expenses", "purchases"
  add_foreign_key "refresh_tokens", "users"
  add_foreign_key "savings_goals", "households"
  add_foreign_key "savings_movements", "buckets"
  add_foreign_key "savings_movements", "households"
  add_foreign_key "savings_movements", "months"
  add_foreign_key "savings_movements", "savings_goals"
  add_foreign_key "savings_movements", "users", column: "created_by_id"
  add_foreign_key "tags", "households"
  add_foreign_key "users", "households"
end
