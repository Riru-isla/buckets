<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import { useBudgetStore } from '@/stores/budget'
import { useCatalogStore } from '@/stores/catalog'
import { usePurchasesStore } from '@/stores/purchases'
import { useSavingsStore } from '@/stores/savings'
import { useAssistantStore } from '@/stores/assistant'
import { useAction } from '@/composables/useAction'
import { parseAmount } from '@/utils/money'
import { paymentSource } from '@/utils/savings'
import MoneyText from '@/components/MoneyText.vue'

const router = useRouter()
const budget = useBudgetStore()
const catalog = useCatalogStore()
const purchases = usePurchasesStore()
const savings = useSavingsStore()
const assistant = useAssistantStore()
const prefilled = ref(false)
const { busy, error, run } = useAction()

const loaded = ref(false)
const loadFailed = ref(false)
const form = reactive({
  name: '',
  category_id: null,
  total: '',
  // outright: all at once from savings · parts: upfront + monthly · existing: already being paid
  how: 'parts',
  upfront: '',
  upfrontSource: 'savings', // 'savings' (free), 'goal:<id>' or 'other'
  monthly: '',
  bucket_id: null,
  firstPayment: 'next_month',
  note: '',
})

// Only read once loading succeeded.
const buckets = computed(() => budget.month.allocations)
const paysMonthly = computed(() => form.how !== 'outright')

onMounted(async () => {
  loadFailed.value = !(await run(() =>
    Promise.all([budget.loadCurrentMonth(), catalog.loadCategories(), savings.load()]),
  ))
  loaded.value = true
  if (loadFailed.value) return
  form.category_id =
    (catalog.categories.find((c) => c.name === 'Shopping') ?? catalog.categories[0])?.id ?? null
  form.bucket_id = buckets.value[0]?.bucket_id ?? null
  applyPrefill()
})

// The assistant can fill this form in (it never saves: the user does).
watch(() => assistant.prefill, applyPrefill)

// Takes the values the assistant filled in, keeping only those that match
// this form's choices (a bucket, category or goal that exists).
function applyPrefill() {
  if (!loaded.value || loadFailed.value) return
  const prefill = assistant.takePrefill('purchase')
  if (!prefill) return
  const v = prefill.values
  const known = (list, id) => list.some((item) => item === id)
  Object.assign(form, {
    name: v.name ?? '',
    total: forInput(v.total_amount),
    how: ['outright', 'parts', 'existing'].includes(v.how) ? v.how : 'parts',
    upfront: forInput(v.upfront_amount),
    monthly: forInput(v.monthly_amount),
    firstPayment: v.first_payment === 'this_month' ? 'this_month' : 'next_month',
    note: v.note ?? '',
  })
  const goals = savings.goals.map((g) => `goal:${g.id}`)
  form.upfrontSource = known(['savings', 'other', ...goals], v.upfront_source)
    ? v.upfront_source
    : 'savings'
  if (
    known(
      catalog.categories.map((c) => c.id),
      v.category_id,
    )
  )
    form.category_id = v.category_id
  if (
    known(
      buckets.value.map((a) => a.bucket_id),
      v.bucket_id,
    )
  )
    form.bucket_id = v.bucket_id
  error.value = ''
  prefilled.value = true
}

// "1500.00" as the form shows amounts: "1500,00".
function forInput(amount) {
  return amount ? amount.replace('.', ',') : ''
}

// Paying outright always comes from savings: free savings or a goal.
function fromSavings(choice) {
  return choice === 'other' ? 'savings' : choice
}

function fail(message) {
  error.value = message
  return null
}

// Turns the form into the API payload, or null (with an error shown).
function payload() {
  const total = parseAmount(form.total)
  if (!form.name.trim()) return fail('Give the purchase a name.')
  if (total === null || Number(total) === 0) return fail('Enter the total you will pay, e.g. 1300')

  const data = {
    name: form.name.trim(),
    category_id: form.category_id,
    total_amount: total,
    note: form.note.trim() || null,
  }
  if (form.how === 'outright')
    return {
      ...data,
      upfront: { amount: total, ...paymentSource(fromSavings(form.upfrontSource)) },
    }

  const monthly = parseAmount(form.monthly)
  if (monthly === null || Number(monthly) === 0) return fail('Enter the monthly payment, e.g. 200')
  const upfront = form.upfront.trim() === '' ? null : parseAmount(form.upfront)
  if (form.upfront.trim() !== '' && upfront === null)
    return fail('Enter the amount already paid, e.g. 300')

  return {
    ...data,
    monthly_amount: monthly,
    bucket_id: form.bucket_id,
    first_payment: form.firstPayment,
    upfront: upfront && {
      amount: upfront,
      ...paymentSource(form.how === 'existing' ? 'before_tracking' : form.upfrontSource),
    },
  }
}

async function submit() {
  const data = payload()
  if (!data) return
  let created
  if (await run(async () => (created = await purchases.create(data)))) {
    assistant.stepSaved('purchase')
    router.push(`/purchases/${created.id}`)
  }
}
</script>

<template>
  <main class="page">
    <RouterLink to="/purchases" class="back">← Purchases</RouterLink>
    <h1>New purchase</h1>

    <p v-if="!loaded" class="muted">Loading…</p>
    <p v-else-if="loadFailed" class="form-error" role="alert">
      Couldn't load the form: {{ error }}
    </p>
    <form v-else class="card stack" @submit.prevent="submit">
      <p v-if="prefilled" class="prefill-note" role="status">
        📝 Filled in by the assistant. Check everything, then click “Add purchase”.
      </p>
      <label>
        What is it?
        <input v-model="form.name" maxlength="100" placeholder="e.g. iPhone, E-drum kit" />
      </label>
      <label>
        Total you will pay
        <input
          v-model="form.total"
          inputmode="decimal"
          autocomplete="off"
          placeholder="e.g. 1300"
        />
        <small class="muted">Everything that will leave your account, interest included.</small>
      </label>
      <label>
        Category
        <select v-model="form.category_id">
          <option v-for="category in catalog.categories" :key="category.id" :value="category.id">
            {{ category.name }}
          </option>
        </select>
      </label>

      <fieldset class="choice">
        <legend>How do you pay for it?</legend>
        <label class="inline">
          <input v-model="form.how" type="radio" name="how" value="outright" />
          All at once from savings
        </label>
        <label class="inline">
          <input v-model="form.how" type="radio" name="how" value="parts" />
          In monthly payments
        </label>
        <label class="inline">
          <input v-model="form.how" type="radio" name="how" value="existing" />
          I'm already paying it off
        </label>
      </fieldset>

      <template v-if="form.how === 'outright'">
        <label v-if="savings.goals.length">
          Paid from
          <select v-model="form.upfrontSource">
            <option value="savings">My free savings</option>
            <option v-for="goal in savings.goals" :key="goal.id" :value="`goal:${goal.id}`">
              Goal: {{ goal.name }}
            </option>
          </select>
        </label>
        <p class="muted">
          Taken from your savings fund (<MoneyText :amount="savings.free ?? '0.00'" /> free right
          now).
        </p>
      </template>

      <template v-if="paysMonthly">
        <label>
          {{ form.how === 'existing' ? 'Already paid before using Buckets' : 'Paid upfront' }}
          <span class="muted">(optional)</span>
          <input
            v-model="form.upfront"
            inputmode="decimal"
            autocomplete="off"
            placeholder="e.g. 300"
          />
        </label>
        <label v-if="form.how === 'parts'">
          Upfront paid from
          <select v-model="form.upfrontSource">
            <option value="savings">
              {{ savings.goals.length ? 'My free savings' : 'My savings fund' }}
            </option>
            <option v-for="goal in savings.goals" :key="goal.id" :value="`goal:${goal.id}`">
              Goal: {{ goal.name }}
            </option>
            <option value="other">Somewhere else</option>
          </select>
        </label>
        <label>
          Monthly payment
          <input
            v-model="form.monthly"
            inputmode="decimal"
            autocomplete="off"
            placeholder="e.g. 200"
          />
        </label>
        <label>
          Paid from bucket
          <select v-model="form.bucket_id">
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
          First monthly payment
          <select v-model="form.firstPayment">
            <option value="this_month">This month</option>
            <option value="next_month">Next month</option>
          </select>
        </label>
      </template>

      <label>
        Note <span class="muted">(optional)</span>
        <textarea v-model="form.note" rows="2" maxlength="500"></textarea>
      </label>

      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <button type="submit" :disabled="busy">Add purchase</button>
    </form>
  </main>
</template>
