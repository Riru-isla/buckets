<script setup>
import { computed, onMounted } from 'vue'
import { useAuthStore } from '@/stores/auth'
import { useInsightsStore } from '@/stores/insights'
import { useAction } from '@/composables/useAction'
import { bucketClass } from '@/utils/colors'
import { monthLabel } from '@/utils/dates'
import { compareAmounts, formatWhole, percentage } from '@/utils/money'
import DifferenceBadge from '@/components/DifferenceBadge.vue'
import MiniBars from '@/components/MiniBars.vue'
import MoneyText from '@/components/MoneyText.vue'
import MonthlyChart from '@/components/MonthlyChart.vue'
import StatTile from '@/components/StatTile.vue'

const KINDS = {
  new: 'new',
  more: 'more than last month',
  less: 'less than last month',
  gone: 'not this month',
  not_paid_yet: 'not paid yet',
}

const auth = useAuthStore()
const insights = useInsightsStore()
const { busy, error, run } = useAction()

const report = computed(() => insights.report)
const threshold = computed(() => formatWhole(report.value.change_threshold, auth.currency))
const ordered = computed(() =>
  [...insights.months].sort((a, b) => a.starts_on.localeCompare(b.starts_on)),
)
const position = computed(() => ordered.value.findIndex((m) => m.id === report.value?.month.id))
const olderMonth = computed(() => ordered.value[position.value - 1] ?? null)
const newerMonth = computed(() => ordered.value[position.value + 1] ?? null)

onMounted(() => show(null))

function show(monthId) {
  return run(() => insights.load(monthId))
}

function title(month) {
  return monthLabel(month)
}

// Widest bar in the categories list: this month or last, whichever is bigger.
const categoryScale = computed(() =>
  Math.max(
    0,
    ...report.value.categories.flatMap((c) => [Number(c.spent), Number(c.previous_spent)]),
  ),
)

// Spending more is 'up' (red), spending less is 'down' (green).
function direction(change) {
  return compareAmounts(change, '0') > 0 ? 'up' : 'down'
}

function share(amount, total) {
  return percentage(amount, total)
}
</script>

<template>
  <main class="page wide insights">
    <header class="page-header">
      <p class="eyebrow">Insights</p>
      <h1>Where your money went</h1>
    </header>

    <nav v-if="report" class="month-switch" aria-label="Month">
      <button
        type="button"
        class="secondary small"
        :disabled="!olderMonth || busy"
        @click="show(olderMonth.id)"
      >
        ← <span class="visually-hidden">Previous month</span>
      </button>
      <span class="month-switch-label">
        {{ title(report.month) }}<span v-if="report.month.so_far" class="muted"> · so far</span>
      </span>
      <button
        type="button"
        class="secondary small"
        :disabled="!newerMonth || busy"
        @click="show(newerMonth.id)"
      >
        <span class="visually-hidden">Next month</span> →
      </button>
    </nav>

    <p v-if="error" class="form-error" role="alert">Couldn't load insights: {{ error }}</p>
    <p v-else-if="!report" class="muted">Loading…</p>
    <div v-else class="insights-body" :class="{ refreshing: busy }">
      <p v-if="report.month.so_far" class="muted">
        {{ title(report.month) }} isn't over yet: it's compared with full months, so some bills may
        still be missing.
      </p>

      <section class="stat-row" aria-label="Totals">
        <StatTile
          label="Spent"
          :amount="report.totals.spent"
          :versus="report.totals.previous_spent"
          :usual="report.totals.average_spent"
        />
        <StatTile label="Income" :amount="report.totals.income" up-is-good />
        <StatTile
          v-if="report.totals.saved !== null"
          label="Sent to savings"
          :amount="report.totals.saved"
          up-is-good
        />
        <StatTile
          v-else
          label="Savings fund"
          :amount="report.totals.savings_balance"
          note="Leftovers are added at close"
        />
        <StatTile
          label="Purchase payments"
          :amount="report.totals.purchase_payments"
          note="Paid from your buckets"
        />
      </section>

      <section class="card" aria-labelledby="insight-buckets-title">
        <h2 id="insight-buckets-title">
          {{ report.previous ? 'Spending: this month vs last month' : 'Spending this month' }}
        </h2>
        <p v-if="report.previous" class="muted small-text legend-note">
          The <span class="meter-tick-key" aria-hidden="true"></span> line on each bar marks what
          you'd spent by the end of last month.
        </p>
        <ul class="insight-rows">
          <li
            v-for="bucket in report.buckets"
            :key="bucket.bucket_id"
            class="insight-row"
            :class="bucketClass(bucket.color)"
          >
            <div class="row-head">
              <span class="row-name"><span class="color-dot static"></span>{{ bucket.name }}</span>
              <span
                ><MoneyText :amount="bucket.spent" /> of <MoneyText :amount="bucket.planned"
              /></span>
            </div>
            <div class="meter insight-meter" aria-hidden="true">
              <span
                class="meter-spent"
                :style="{ width: `${share(bucket.spent, bucket.planned)}%` }"
              ></span>
              <span
                v-if="report.previous"
                class="meter-tick"
                :style="{ left: `${share(bucket.previous_spent, bucket.planned)}%` }"
              ></span>
            </div>
            <p v-if="report.previous" class="muted small-text">
              Last month <MoneyText :amount="bucket.previous_spent" /><template
                v-if="bucket.average_spent"
              >
                · usually <MoneyText :amount="bucket.average_spent"
              /></template>
              <DifferenceBadge :spent="bucket.spent" :previous="bucket.previous_spent" />
            </p>
          </li>
        </ul>
      </section>

      <section v-if="report.previous" class="card" aria-labelledby="changes-title">
        <h2 id="changes-title">What changed since {{ title(report.previous) }}</h2>
        <p class="muted small-text">
          Differences between months smaller than {{ threshold }} aren't shown. All categories are
          listed below.
        </p>
        <p v-if="report.changes.length === 0" class="muted">
          Nothing changed by {{ threshold }} or more.
        </p>
        <div v-else class="changes">
          <article v-for="change in report.changes" :key="change.category_id" class="change">
            <h3>
              {{ change.name }}
              <span class="change-amount" :class="direction(change.change)">
                <span aria-hidden="true"
                  >{{ direction(change.change) === 'up' ? '▲' : '▼' }}&nbsp;</span
                >
                <MoneyText :amount="change.change" signed />
              </span>
            </h3>
            <ul class="change-list">
              <li v-for="expense in change.expenses" :key="expense.description">
                <span
                  >{{ expense.description }}
                  <span class="muted">· {{ KINDS[expense.kind] }}</span></span
                >
                <span class="change-amount" :class="direction(expense.change)">
                  <MoneyText :amount="expense.change" signed />
                </span>
              </li>
            </ul>
          </article>
        </div>
      </section>

      <section class="card" aria-labelledby="categories-insight-title">
        <h2 id="categories-insight-title">Categories</h2>
        <p v-if="report.categories.length === 0" class="muted">Nothing spent yet.</p>
        <ul v-else class="insight-rows">
          <li
            v-for="category in report.categories"
            :key="category.category_id"
            class="insight-row category-row"
          >
            <div class="row-head">
              <span class="row-name">{{ category.name }}</span>
              <span class="category-figures">
                <MiniBars :values="category.trend" />
                <MoneyText :amount="category.spent" />
              </span>
            </div>
            <div class="category-bar" aria-hidden="true">
              <span
                class="category-fill"
                :style="{ width: `${share(category.spent, categoryScale)}%` }"
              ></span>
              <span
                v-if="report.previous"
                class="meter-tick"
                :style="{ left: `${share(category.previous_spent, categoryScale)}%` }"
              ></span>
            </div>
            <p v-if="report.previous" class="muted small-text">
              Last month <MoneyText :amount="category.previous_spent" /><template
                v-if="category.average_spent"
              >
                · usually <MoneyText :amount="category.average_spent"
              /></template>
            </p>
          </li>
        </ul>
      </section>

      <section v-if="report.tags.length" class="card" aria-labelledby="tags-insight-title">
        <h2 id="tags-insight-title">Tags</h2>
        <table class="insight-table">
          <thead>
            <tr>
              <th scope="col">Tag</th>
              <th scope="col">{{ title(report.month) }}</th>
              <th v-if="report.previous" scope="col">Last month</th>
              <th v-if="report.previous" scope="col">vs last month</th>
              <th scope="col">Last {{ report.trend.length }} months</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="tag in report.tags" :key="tag.name">
              <th scope="row">#{{ tag.name }}</th>
              <td><MoneyText :amount="tag.spent" /></td>
              <td v-if="report.previous"><MoneyText :amount="tag.previous_spent" /></td>
              <td v-if="report.previous">
                <DifferenceBadge
                  :spent="tag.spent"
                  :previous="tag.previous_spent"
                  label="last month"
                />
              </td>
              <td><MoneyText :amount="tag.total" /></td>
            </tr>
          </tbody>
        </table>
      </section>

      <section class="card" aria-labelledby="months-title">
        <h2 id="months-title">Month by month</h2>
        <p class="muted small-text">
          Columns are what you spent, the gray line is what you planned in your buckets. A dot marks
          a month with unusual income, like a sale or a bonus.
        </p>
        <MonthlyChart :months="report.trend" />
      </section>
    </div>
  </main>
</template>
