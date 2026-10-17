<script setup>
import { computed, onMounted } from 'vue'
import { RouterLink } from 'vue-router'
import { usePurchasesStore } from '@/stores/purchases'
import { useAction } from '@/composables/useAction'
import PurchaseProgress from '@/components/PurchaseProgress.vue'

const purchases = usePurchasesStore()
const { error, run } = useAction()

onMounted(() => run(() => purchases.load()))

const paying = computed(() => purchases.list.filter((p) => !p.paid_off))
const paidOff = computed(() => purchases.list.filter((p) => p.paid_off))
</script>

<template>
  <main class="page">
    <header class="page-header">
      <p class="eyebrow">Purchases</p>
      <h1>Big things</h1>
      <p class="muted">Things you pay outright from savings, or in parts every month.</p>
    </header>
    <RouterLink to="/purchases/new" class="button-link primary">+ New purchase</RouterLink>

    <p v-if="error" class="form-error" role="alert">Couldn't load your purchases: {{ error }}</p>
    <p v-else-if="purchases.list.length === 0" class="card muted">
      Nothing yet. Add something you're paying for, like a phone in monthly payments or a bike you
      bought from savings.
    </p>

    <section v-if="paying.length" class="stack" aria-labelledby="paying-title">
      <h2 id="paying-title">Paying off</h2>
      <RouterLink
        v-for="purchase in paying"
        :key="purchase.id"
        :to="`/purchases/${purchase.id}`"
        class="card purchase-card"
      >
        <span class="row-head">
          <span class="row-name">{{ purchase.name }}</span>
          <span class="tag">{{ purchase.category_name }}</span>
        </span>
        <PurchaseProgress :purchase="purchase" />
      </RouterLink>
    </section>

    <section v-if="paidOff.length" class="stack" aria-labelledby="paid-off-title">
      <h2 id="paid-off-title">Paid off</h2>
      <RouterLink
        v-for="purchase in paidOff"
        :key="purchase.id"
        :to="`/purchases/${purchase.id}`"
        class="card purchase-card"
      >
        <span class="row-head">
          <span class="row-name">{{ purchase.name }}</span>
          <span class="tag">{{ purchase.category_name }}</span>
        </span>
        <PurchaseProgress :purchase="purchase" />
      </RouterLink>
    </section>
  </main>
</template>
