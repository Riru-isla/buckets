<script setup>
import { computed } from 'vue'
import { monthLabel } from '@/utils/dates'
import { percentage } from '@/utils/money'
import MoneyText from './MoneyText.vue'

const props = defineProps({ purchase: { type: Object, required: true } })

const share = computed(() => percentage(props.purchase.paid_amount, props.purchase.total_amount))
// Only shown while payments are left, so the server always sends the month.
const lastMonth = computed(() => {
  const [year, month] = props.purchase.last_payment_month.split('-').map(Number)
  return monthLabel({ year, month })
})
</script>

<template>
  <div class="purchase-progress">
    <div
      class="bar"
      role="progressbar"
      :aria-label="`${purchase.name} paid`"
      aria-valuemin="0"
      aria-valuemax="100"
      :aria-valuenow="Math.round(share)"
    >
      <span
        class="bar-fill"
        :class="{ done: purchase.paid_off }"
        :style="{ width: `${share}%` }"
      ></span>
    </div>
    <p class="purchase-figures">
      <span
        ><MoneyText :amount="purchase.paid_amount" /> of
        <MoneyText :amount="purchase.total_amount" /> paid</span
      >
      <strong v-if="purchase.paid_off" class="success">Paid off</strong>
      <span v-else><MoneyText :amount="purchase.remaining" /> left</span>
    </p>
    <p v-if="!purchase.paid_off && purchase.monthly_amount" class="muted">
      <MoneyText :amount="purchase.monthly_amount" /> a month from {{ purchase.bucket_name
      }}<template v-if="purchase.payments_left">
        · {{ purchase.payments_left }}
        {{ purchase.payments_left === 1 ? 'payment' : 'payments' }} left, the last in
        {{ lastMonth }}</template
      >
    </p>
  </div>
</template>
