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

ActiveRecord::Schema[8.1].define(version: 2026_10_15_193603) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "bucket_allocations", force: :cascade do |t|
    t.bigint "month_id", null: false
    t.bigint "bucket_id", null: false
    t.decimal "amount", precision: 12, scale: 2, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["bucket_id"], name: "index_bucket_allocations_on_bucket_id"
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
    t.index "household_id, lower((name)::text)", name: "index_buckets_unique_active_name", unique: true, where: "(archived_at IS NULL)"
    t.index ["household_id"], name: "index_buckets_on_household_id"
    t.check_constraint "monthly_amount >= 0::numeric", name: "buckets_monthly_amount_non_negative"
  end

  create_table "households", force: :cascade do |t|
    t.string "name", null: false
    t.string "invite_code", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["invite_code"], name: "index_households_on_invite_code", unique: true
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

  create_table "months", force: :cascade do |t|
    t.bigint "household_id", null: false
    t.date "starts_on", null: false
    t.integer "status", default: 0, null: false
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["household_id", "starts_on"], name: "index_months_on_household_id_and_starts_on", unique: true
    t.index ["household_id"], name: "index_months_on_household_id"
    t.index ["household_id"], name: "index_months_one_open_per_household", unique: true, where: "(status = 0)"
    t.check_constraint "EXTRACT(day FROM starts_on) = 1::numeric", name: "months_starts_on_first_day"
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

  add_foreign_key "bucket_allocations", "buckets"
  add_foreign_key "bucket_allocations", "months"
  add_foreign_key "buckets", "households"
  add_foreign_key "income_entries", "income_sources"
  add_foreign_key "income_entries", "months"
  add_foreign_key "income_sources", "households"
  add_foreign_key "months", "households"
  add_foreign_key "refresh_tokens", "users"
  add_foreign_key "users", "households"
end
