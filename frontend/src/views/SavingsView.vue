<script setup>
import { onMounted, ref } from 'vue'
import { useSavingsStore } from '@/stores/savings'
import { useAction } from '@/composables/useAction'
import { bucketClass } from '@/utils/colors'
import { shortDate } from '@/utils/dates'
import { parseAmount } from '@/utils/money'
import MoneyText from '@/components/MoneyText.vue'
import SavingsGoals from '@/components/SavingsGoals.vue'

const savings = useSavingsStore()
const loading = useAction()
const moving = useAction()

const direction = ref('deposit') // 'deposit' | 'withdrawal'
const amount = ref('')
const description = ref('')
const goalId = ref('') // '' = free savings

onMounted(() => loading.run(() => savings.load()))

// "3 Nov · BMW": the date, and the goal the money came from or went to.
function movementMeta(movement) {
  return [shortDate(movement.occurred_on), movement.savings_goal_name].filter(Boolean).join(' · ')
}

async function submit() {
  const value = parseAmount(amount.value)
  if (value === null || Number(value) === 0) {
    moving.error.value = 'Enter an amount, e.g. 200'
    return
  }
  const action = direction.value === 'deposit' ? savings.deposit : savings.withdraw
  if (await moving.run(() => action(value, description.value.trim(), goalId.value || null))) {
    amount.value = ''
    description.value = ''
  }
}
</script>

<template>
  <main class="page">
    <header class="page-header">
      <p class="eyebrow">{{ savings.goals.length ? 'Free savings' : 'Savings fund' }}</p>
      <h1 v-if="savings.balance !== null">
        <MoneyText :amount="savings.free ?? savings.balance" />
      </h1>
      <p v-if="savings.goals.length" class="fund-split">
        Free to use or set aside. You also have <MoneyText :amount="savings.setAside" /> set aside
        for goals, for a total of <MoneyText :amount="savings.balance" />.
      </p>
      <p class="muted">
        What you've put aside over the months. Leftovers go here when you close a month.
      </p>
    </header>

    <p v-if="loading.error.value" class="form-error" role="alert">
      Couldn't load your savings: {{ loading.error.value }}
    </p>

    <SavingsGoals />

    <form class="card stack" aria-labelledby="move-title" @submit.prevent="submit">
      <h2 id="move-title">Add or take out money</h2>
      <fieldset class="choice segmented">
        <legend class="visually-hidden">Direction</legend>
        <label class="inline">
          <input v-model="direction" type="radio" name="direction" value="deposit" />
          Add money
        </label>
        <label class="inline">
          <input v-model="direction" type="radio" name="direction" value="withdrawal" />
          Take money out
        </label>
      </fieldset>
      <div class="add-form">
        <input
          v-model="amount"
          aria-label="Amount"
          placeholder="Amount"
          inputmode="decimal"
          autocomplete="off"
        />
        <input
          v-model="description"
          aria-label="What for"
          :placeholder="direction === 'deposit' ? 'e.g. Birthday money' : 'e.g. Concert tickets'"
          maxlength="100"
        />
        <select v-if="savings.goals.length" v-model="goalId" aria-label="Which savings">
          <option value="">
            {{ direction === 'deposit' ? 'To free savings' : 'From free savings' }}
          </option>
          <option v-for="goal in savings.goals" :key="goal.id" :value="goal.id">
            {{ direction === 'deposit' ? 'To' : 'From' }} {{ goal.name }}
          </option>
        </select>
        <button type="submit" :disabled="moving.busy.value">
          {{ direction === 'deposit' ? 'Add to savings' : 'Take out of savings' }}
        </button>
      </div>
      <p v-if="moving.error.value" class="form-error" role="alert">{{ moving.error.value }}</p>
    </form>

    <section class="card" aria-labelledby="history-title">
      <h2 id="history-title">History</h2>
      <p v-if="savings.movements.length === 0" class="muted">
        Nothing yet. Close a month and send its leftovers here, or add money above.
      </p>
      <ul v-else class="expense-list">
        <li
          v-for="movement in savings.movements"
          :key="movement.id"
          class="expense-row movement"
          :class="movement.bucket_color ? ['colored-row', bucketClass(movement.bucket_color)] : []"
        >
          <span class="expense-main">
            <span class="expense-description">{{ movement.description }}</span>
            <span class="expense-meta">
              {{ movementMeta(movement) }} · balance
              <MoneyText :amount="movement.balance_after" />
            </span>
          </span>
          <span class="expense-side"><MoneyText :amount="movement.amount" signed /></span>
        </li>
      </ul>
    </section>
  </main>
</template>
