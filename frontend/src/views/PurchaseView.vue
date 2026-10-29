<script setup>
import { computed, onMounted, ref } from 'vue'
import { RouterLink, useRoute, useRouter } from 'vue-router'
import { usePurchasesStore } from '@/stores/purchases'
import { useSavingsStore } from '@/stores/savings'
import { useAction } from '@/composables/useAction'
import { bucketClass } from '@/utils/colors'
import { monthLabel, shortDate } from '@/utils/dates'
import { parseAmount } from '@/utils/money'
import { paymentSource } from '@/utils/savings'
import ConfirmButton from '@/components/ConfirmButton.vue'
import EditableAmount from '@/components/EditableAmount.vue'
import MoneyText from '@/components/MoneyText.vue'
import PurchaseProgress from '@/components/PurchaseProgress.vue'

const SOURCES = {
  savings: 'From savings',
  before_tracking: 'Paid before Buckets',
  other: 'Paid elsewhere',
}

const route = useRoute()
const router = useRouter()
const purchases = usePurchasesStore()
const savings = useSavingsStore()
const loading = useAction()
const action = useAction()
const extra = useAction()
const noting = useAction()
// The note (e.g. the real price, what the loan costs) is edited in place.
const editingNote = ref(false)
const noteDraft = ref('')

const purchase = computed(() => purchases.current)
const extraAmount = ref('')
const extraSource = ref('savings') // 'savings' (free), 'goal:<id>' or 'other'
const simulation = ref(null)

onMounted(() => {
  loadGoals()
  return loading.run(() => purchases.fetch(Number(route.params.id)))
})

// Goals are only extra choices for paying from savings: the page works without them.
async function loadGoals() {
  try {
    await savings.load()
  } catch {
    // Paying from free savings or elsewhere still works.
  }
}

function startNote() {
  noteDraft.value = purchase.value.note ?? ''
  noting.error.value = ''
  editingNote.value = true
}

// Saving it empty removes the note.
async function saveNote() {
  const note = noteDraft.value.trim() || null
  if (await noting.run(() => purchases.update(purchase.value.id, { note })))
    editingNote.value = false
}

function isoMonth(iso) {
  const [year, month] = iso.split('-').map(Number)
  return monthLabel({ year, month })
}

function source(payment) {
  return payment.kind === 'bucket' ? payment.bucket_name : SOURCES[payment.kind]
}

function parsedExtra() {
  const amount = parseAmount(extraAmount.value)
  if (amount === null || Number(amount) === 0) {
    extra.error.value = 'Enter an amount, e.g. 300'
    return null
  }
  return amount
}

async function preview() {
  const amount = parsedExtra()
  if (amount)
    await extra.run(
      async () => (simulation.value = await purchases.simulate(purchase.value.id, amount)),
    )
}

async function payExtra() {
  const amount = parsedExtra()
  if (!amount) return
  const paid = await extra.run(() =>
    purchases.pay(purchase.value.id, {
      amount,
      ...paymentSource(extraSource.value),
      description: 'Extra payment',
    }),
  )
  if (paid) {
    extraAmount.value = ''
    simulation.value = null
  }
}

async function remove() {
  if (await action.run(() => purchases.remove(purchase.value.id))) router.push('/purchases')
}
</script>

<template>
  <main class="page">
    <RouterLink to="/purchases" class="back">← Purchases</RouterLink>
    <p v-if="loading.error.value" class="form-error" role="alert">
      Couldn't load this purchase: {{ loading.error.value }}
    </p>
    <p v-else-if="!purchase" class="muted">Loading…</p>
    <template v-else>
      <header class="page-header">
        <p class="eyebrow">{{ purchase.category_name }}</p>
        <h1>{{ purchase.name }}</h1>
      </header>

      <section class="card stack" aria-labelledby="note-title">
        <div class="row-head">
          <h2 id="note-title">Note</h2>
          <button v-if="!editingNote" type="button" class="link" @click="startNote">
            {{ purchase.note ? 'Edit' : 'Add a note' }}
          </button>
        </div>
        <form v-if="editingNote" class="stack" @submit.prevent="saveNote">
          <label for="purchase-note" class="visually-hidden">Note</label>
          <textarea
            id="purchase-note"
            v-model="noteDraft"
            rows="4"
            maxlength="500"
            placeholder="e.g. the real price, what the loan costs"
          ></textarea>
          <div class="goal-actions">
            <button type="submit" class="small" :disabled="noting.busy.value">Save</button>
            <button type="button" class="small secondary" @click="editingNote = false">
              Cancel
            </button>
          </div>
        </form>
        <p v-else-if="purchase.note" class="purchase-note">{{ purchase.note }}</p>
        <p v-else class="muted">No note yet.</p>
        <p v-if="noting.error.value" class="form-error" role="alert">{{ noting.error.value }}</p>
      </section>

      <section class="card" aria-label="Progress">
        <PurchaseProgress :purchase="purchase" />
        <div v-if="!purchase.paid_off && purchase.monthly_amount" class="row-head">
          <span class="amount-label">Monthly payment (from next month)</span>
          <EditableAmount
            :value="purchase.monthly_amount"
            label="Monthly payment"
            @save="
              (value) => action.run(() => purchases.update(purchase.id, { monthly_amount: value }))
            "
          />
        </div>
        <p v-if="action.error.value" class="form-error" role="alert">{{ action.error.value }}</p>
      </section>

      <form
        v-if="!purchase.paid_off"
        class="card stack"
        aria-labelledby="extra-title"
        @submit.prevent="payExtra"
      >
        <h2 id="extra-title">Pay extra</h2>
        <div class="add-form">
          <input
            v-model="extraAmount"
            aria-label="Extra amount"
            placeholder="Amount"
            inputmode="decimal"
            autocomplete="off"
            @input="simulation = null"
          />
          <select v-model="extraSource" aria-label="Paid from">
            <option value="savings">
              {{ savings.goals.length ? 'From my free savings' : 'From my savings fund' }}
            </option>
            <option v-for="goal in savings.goals" :key="goal.id" :value="`goal:${goal.id}`">
              From goal: {{ goal.name }}
            </option>
            <option value="other">From somewhere else</option>
          </select>
        </div>
        <p v-if="simulation" class="simulation" role="status">
          <template v-if="simulation.payments_left_after === 0"
            >That pays it off completely.</template
          >
          <template v-else-if="simulation.months_saved">
            {{ simulation.payments_left_after }} payments left instead of
            {{ simulation.payments_left }}: done in
            {{ isoMonth(simulation.last_payment_month_after) }} instead of
            {{ isoMonth(simulation.last_payment_month) }}.
          </template>
          <template v-else>
            <MoneyText :amount="simulation.remaining_after" /> left afterwards, same number of
            payments.
          </template>
        </p>
        <p v-if="extra.error.value" class="form-error" role="alert">{{ extra.error.value }}</p>
        <div class="step-actions">
          <button type="button" class="secondary" :disabled="extra.busy.value" @click="preview">
            See what changes
          </button>
          <button type="submit" :disabled="extra.busy.value">Pay</button>
        </div>
      </form>

      <section class="card" aria-labelledby="payments-title">
        <h2 id="payments-title">Payments</h2>
        <p v-if="purchase.payments.length === 0" class="muted">No payments yet.</p>
        <ul v-else class="expense-list">
          <li
            v-for="(payment, index) in purchase.payments"
            :key="index"
            class="expense-row"
            :class="[
              payment.status,
              payment.bucket_color ? ['colored-row', bucketClass(payment.bucket_color)] : [],
            ]"
          >
            <span class="expense-main">
              <span class="expense-description">{{ payment.description }}</span>
              <span class="expense-meta">
                {{ source(payment) }} ·
                {{
                  payment.status === 'expected' ? 'expected this month' : shortDate(payment.date)
                }}
              </span>
            </span>
            <span class="expense-side"><MoneyText :amount="payment.amount" /></span>
          </li>
        </ul>
      </section>

      <ConfirmButton
        v-if="purchase.payments.length === 0"
        label="Delete purchase"
        prompt="Delete this purchase?"
        confirm-label="Delete"
        @confirm="remove"
      />
    </template>
  </main>
</template>
