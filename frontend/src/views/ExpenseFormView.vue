<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { RouterLink, useRoute, useRouter } from 'vue-router'
import { useBudgetStore } from '@/stores/budget'
import { useCatalogStore } from '@/stores/catalog'
import { useExpensesStore } from '@/stores/expenses'
import { usePurchasesStore } from '@/stores/purchases'
import { useReceiptsStore } from '@/stores/receipts'
import { useAssistantStore } from '@/stores/assistant'
import { useAction } from '@/composables/useAction'
import { todayISO } from '@/utils/dates'
import { parseAmount } from '@/utils/money'
import { lastBucket, rememberBucket } from '@/utils/preferences'
import ConfirmButton from '@/components/ConfirmButton.vue'
import PrefillNote from '@/components/PrefillNote.vue'
import ReceiptPhoto from '@/components/ReceiptPhoto.vue'
import TagInput from '@/components/TagInput.vue'

const route = useRoute()
const router = useRouter()
const budget = useBudgetStore()
const catalog = useCatalogStore()
const expenses = useExpensesStore()
const purchases = usePurchasesStore()
const receipts = useReceiptsStore()
const assistant = useAssistantStore()
// Filled in by the assistant (e.g. a step of the guided setup).
const prefilled = ref(false)
const { busy, error, run } = useAction()

const expenseId = computed(() => (route.params.id ? Number(route.params.id) : null))
// A new expense from a receipt photo: filled in with what the model read.
const receiptId = computed(() =>
  !expenseId.value && route.query.receipt ? Number(route.query.receipt) : null,
)
const receipt = ref(null)
const loaded = ref(false)
const loadFailed = ref(false)
const original = ref(null)
// Fields the user picked themselves are never overwritten by suggestions.
const touched = reactive({ bucket: false, category: false })
const form = reactive({
  amount: '',
  description: '',
  bucket_id: null,
  category_id: null,
  purchase_id: null,
  tags: [],
  paid: true,
  spent_on: todayISO(),
  repeats_monthly: false,
  note: '',
})

// Only read once the month has loaded (form or defaults).
const buckets = computed(() => budget.month.allocations)
// Purchases still being paid, plus the one this expense already belongs to.
const purchaseOptions = computed(() =>
  purchases.list.filter((p) => !p.paid_off || p.id === original.value?.purchase_id),
)
const bucketIds = computed(() => buckets.value.map((a) => a.bucket_id))

onMounted(async () => {
  loadFailed.value = !(await run(async () => {
    await Promise.all([
      budget.loadCurrentMonth(),
      catalog.loadCategories(),
      catalog.loadTags(),
      purchases.load(),
    ])
    if (expenseId.value) fillFrom(await expenses.fetch(expenseId.value))
    else setDefaults()
    if (receiptId.value) fillFromReceipt((receipt.value = await receipts.fetch(receiptId.value)))
  }))
  loaded.value = true
  applyPrefill()
})

// The assistant can fill in a new expense; consecutive setup steps refill it here.
watch(() => assistant.prefill, applyPrefill)

function applyPrefill() {
  if (!loaded.value || loadFailed.value || expenseId.value || receiptId.value) return
  const prefill = assistant.takePrefill('expense')
  if (!prefill) return
  const v = prefill.values
  setDefaults()
  Object.assign(form, {
    amount: v.amount.replace('.', ','),
    description: v.description,
    tags: [...(v.tags ?? [])],
    paid: v.paid !== false,
    spent_on: todayISO(),
    repeats_monthly: v.repeats_monthly === true,
    note: v.note ?? '',
    purchase_id: null,
  })
  const bucket = buckets.value.find(
    (a) => a.bucket_id === v.bucket_id || sameName(a.bucket_name, v.bucket_name),
  )
  if (bucket) form.bucket_id = bucket.bucket_id
  const category = catalog.categories.find(
    (c) => c.id === v.category_id || sameName(c.name, v.category_name),
  )
  if (category) form.category_id = category.id
  touched.bucket = !!bucket
  touched.category = !!category
  error.value = ''
  prefilled.value = true
}

function sameName(a, b) {
  return !!b && a.toLowerCase() === b.toLowerCase()
}

function fillFrom(expense) {
  original.value = expense
  Object.assign(form, {
    amount: expense.amount,
    description: expense.description,
    bucket_id: expense.bucket_id,
    category_id: expense.category_id,
    tags: [...expense.tags],
    paid: expense.status === 'confirmed',
    spent_on: expense.spent_on ?? todayISO(),
    note: expense.note ?? '',
    purchase_id: expense.purchase_id,
    repeats_monthly: expense.repeats_monthly,
  })
}

// Takes what the model read, keeping only buckets and categories that exist.
// Those count as picked, so typing the description doesn't replace them.
function fillFromReceipt({ proposal }) {
  if (!proposal) return
  form.amount = proposal.amount?.replace('.', ',') ?? ''
  form.description = proposal.description
  if (proposal.spent_on) form.spent_on = proposal.spent_on
  form.note = proposal.note ?? ''
  form.tags = [...(proposal.tags ?? [])]
  if (bucketIds.value.includes(proposal.bucket_id)) {
    form.bucket_id = proposal.bucket_id
    touched.bucket = true
  }
  if (catalog.categories.some((c) => c.id === proposal.category_id)) {
    form.category_id = proposal.category_id
    touched.category = true
  }
}

function setDefaults() {
  const preferred = [Number(route.query.bucket), lastBucket()]
  form.bucket_id =
    preferred.find((id) => bucketIds.value.includes(id)) ?? bucketIds.value[0] ?? null
  const other = catalog.categories.find((c) => c.name === 'Other') ?? catalog.categories[0]
  form.category_id = other?.id ?? null
}

// Explains what toggling "Repeats every month" on an existing expense does.
const repeatChange = computed(() => {
  if (!original.value || original.value.repeats_monthly === form.repeats_monthly) return null
  return form.repeats_monthly
    ? 'From next month it will show up as expected.'
    : "Next months won't expect it anymore. This month stays as it is."
})

// "Mercadona" again? Reuse the bucket, category and tags from last time.
async function suggest() {
  const description = form.description.trim()
  if (expenseId.value || !description) return
  const suggestion = await expenses.suggestion(description).catch(() => null)
  if (!suggestion) return
  if (!touched.bucket && bucketIds.value.includes(suggestion.bucket_id))
    form.bucket_id = suggestion.bucket_id
  if (!touched.category && catalog.categories.some((c) => c.id === suggestion.category_id)) {
    form.category_id = suggestion.category_id
  }
  if (form.tags.length === 0) form.tags = [...suggestion.tags]
}

async function submit() {
  const amount = parseAmount(form.amount)
  if (amount === null || Number(amount) === 0) {
    error.value = 'Enter the amount, e.g. 12,50'
    return
  }
  if (!form.description.trim()) {
    error.value = 'What was it for?'
    return
  }
  const payload = {
    repeats_monthly: form.repeats_monthly,
    amount,
    description: form.description.trim(),
    bucket_id: form.bucket_id,
    category_id: form.category_id,
    tags: form.tags,
    purchase_id: form.purchase_id,
    note: form.note.trim() || null,
    status: form.paid ? 'confirmed' : 'expected',
    spent_on: form.paid ? form.spent_on : null,
    ...(receiptId.value && { receipt_id: receiptId.value }),
  }
  const saved = await run(async () => {
    if (expenseId.value) {
      await expenses.update(expenseId.value, payload)
    } else {
      await expenses.create(payload)
      rememberBucket(form.bucket_id)
    }
  })
  // New expenses go back to the dashboard (or the receipts); edits return to the bucket.
  // During a guided setup the next step opens its own form instead.
  if (!saved) return
  if (!expenseId.value && prefilled.value) {
    prefilled.value = false
    const wasStep = assistant.setupStep?.form === 'expense'
    assistant.stepSaved('expense')
    if (wasStep && !assistant.setupFinished) return
  }
  if (expenseId.value) router.push(`/buckets/${form.bucket_id}`)
  else router.push(receiptId.value ? '/receipts' : '/')
}

async function remove() {
  if (await run(() => expenses.remove(expenseId.value)))
    router.push(`/buckets/${original.value.bucket_id}`)
}
</script>

<template>
  <main class="page">
    <RouterLink to="/" class="back">← This month</RouterLink>
    <h1>{{ expenseId ? 'Edit expense' : 'New expense' }}</h1>

    <p v-if="!loaded" class="muted">Loading…</p>
    <p v-else-if="loadFailed" class="form-error" role="alert">
      Couldn't load the form: {{ error }}
    </p>
    <p v-else-if="buckets.length === 0" class="card muted">
      You need a bucket first. <RouterLink to="/plan">Set up your buckets</RouterLink>.
    </p>
    <template v-else>
      <figure v-if="receipt" class="card receipt-preview">
        <ReceiptPhoto :id="receipt.id" />
        <figcaption class="prefill-note" role="status">
          <template v-if="receipt.proposal">
            📝 Filled in from this receipt by {{ receipt.model }}. Check everything, then click “Add
            expense”.
          </template>
          <template v-else
            >The model couldn't read it ({{ receipt.error }}): fill it in by hand.</template
          >
        </figcaption>
      </figure>
      <PrefillNote v-if="prefilled" save="Add expense" />
      <form class="card stack" @submit.prevent="submit">
        <label>
          Amount
          <input
            v-model="form.amount"
            class="big-input"
            inputmode="decimal"
            autocomplete="off"
            placeholder="0,00"
            :autofocus="!expenseId"
          />
        </label>
        <label>
          What was it?
          <input
            v-model="form.description"
            maxlength="100"
            placeholder="e.g. Mercadona"
            @change="suggest"
          />
        </label>
        <label>
          Bucket
          <select v-model="form.bucket_id" @change="touched.bucket = true">
            <option
              v-for="allocation in buckets"
              :key="allocation.bucket_id"
              :value="allocation.bucket_id"
            >
              {{ allocation.bucket_name }}
            </option>
          </select>
        </label>
        <label>
          Category
          <select v-model="form.category_id" @change="touched.category = true">
            <option v-for="category in catalog.categories" :key="category.id" :value="category.id">
              {{ category.name }}
            </option>
          </select>
        </label>
        <label v-if="purchaseOptions.length">
          Part of a purchase <span class="muted">(optional)</span>
          <select v-model="form.purchase_id">
            <option :value="null">No</option>
            <option v-for="purchase in purchaseOptions" :key="purchase.id" :value="purchase.id">
              {{ purchase.name }}
            </option>
          </select>
        </label>
        <div class="field">
          <span class="field-label">Tags</span>
          <TagInput v-model="form.tags" :suggestions="catalog.tagNames" />
        </div>

        <label class="inline">
          <input v-model="form.paid" type="checkbox" />
          Already paid
        </label>
        <label v-if="form.paid">
          Date
          <input v-model="form.spent_on" type="date" required />
        </label>
        <p v-else class="muted">
          It will show as expected in the bucket until you mark it as paid.
        </p>

        <label class="inline">
          <input v-model="form.repeats_monthly" type="checkbox" />
          Repeats every month
        </label>
        <p v-if="repeatChange" class="muted">{{ repeatChange }}</p>

        <label>
          Note <span class="muted">(optional)</span>
          <textarea v-model="form.note" rows="2" maxlength="500"></textarea>
        </label>

        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
        <button type="submit" :disabled="busy">{{ expenseId ? 'Save' : 'Add expense' }}</button>
        <ConfirmButton
          v-if="expenseId"
          label="Delete expense"
          prompt="Delete this expense?"
          confirm-label="Delete"
          @confirm="remove"
        />
      </form>
    </template>
  </main>
</template>
