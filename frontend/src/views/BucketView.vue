<script setup>
import { computed, onMounted, ref, watch } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { useBudgetStore } from '@/stores/budget'
import { useExpensesStore } from '@/stores/expenses'
import { useAction } from '@/composables/useAction'
import { bucketClass } from '@/utils/colors'
import BucketMeter from '@/components/BucketMeter.vue'
import ExpenseRow from '@/components/ExpenseRow.vue'

const route = useRoute()
const budget = useBudgetStore()
const expenses = useExpensesStore()
const { error, run } = useAction()
const loaded = ref(false)

const bucketId = computed(() => Number(route.params.id))
const allocation = computed(
  () => budget.month?.allocations.find((a) => a.bucket_id === bucketId.value) ?? null,
)
const expected = computed(() => expenses.list.filter((e) => e.status === 'expected'))
const confirmed = computed(() => expenses.list.filter((e) => e.status === 'confirmed'))

async function load() {
  loaded.value = false
  await run(() =>
    Promise.all([budget.loadCurrentMonth(), expenses.load({ bucket_id: bucketId.value })]),
  )
  loaded.value = true
}

onMounted(load)
watch(bucketId, load)
</script>

<template>
  <main class="page">
    <RouterLink to="/" class="back">← This month</RouterLink>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
    <p v-else-if="!loaded" class="muted">Loading…</p>
    <p v-else-if="!allocation" class="card muted">This bucket isn't part of the current month.</p>
    <template v-else>
      <h1 class="bucket-title" :class="bucketClass(allocation.bucket_color)">
        {{ allocation.bucket_name }}
      </h1>
      <BucketMeter :allocation="allocation" :link="false" />
      <RouterLink :to="`/expenses/new?bucket=${bucketId}`" class="button-link"
        >+ Add expense</RouterLink
      >

      <section v-if="expected.length" class="card" aria-labelledby="expected-title">
        <h2 id="expected-title">Still expected</h2>
        <ul class="expense-list">
          <ExpenseRow v-for="expense in expected" :key="expense.id" :expense="expense" />
        </ul>
      </section>

      <section class="card" aria-labelledby="spent-title">
        <h2 id="spent-title">Spent</h2>
        <p v-if="confirmed.length === 0" class="muted">Nothing spent from this bucket yet.</p>
        <ul v-else class="expense-list">
          <ExpenseRow v-for="expense in confirmed" :key="expense.id" :expense="expense" />
        </ul>
      </section>
    </template>
  </main>
</template>
