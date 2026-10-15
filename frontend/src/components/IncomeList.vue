<script setup>
import { ref } from 'vue'
import { useBudgetStore } from '@/stores/budget'
import { useAction } from '@/composables/useAction'
import { isZero, parseAmount } from '@/utils/money'
import ConfirmButton from './ConfirmButton.vue'
import EditableAmount from './EditableAmount.vue'
import MoneyText from './MoneyText.vue'

defineProps({ month: { type: Object, required: true } })

const budget = useBudgetStore()
const { busy, error, run } = useAction()

const name = ref('')
const amount = ref('')

async function add() {
  const expected = parseAmount(amount.value)
  if (!name.value.trim() || expected === null) {
    error.value = 'Give the income a name and an expected amount.'
    return
  }
  const added = await run(() =>
    budget.createIncomeSource({ name: name.value.trim(), expected_amount: expected }),
  )
  if (added) {
    name.value = ''
    amount.value = ''
  }
}

function hasDifference(entry) {
  return entry.difference !== null && !isZero(entry.difference)
}
</script>

<template>
  <section class="card" aria-labelledby="income-title">
    <h2 id="income-title">Income</h2>

    <p v-if="month.income_entries.length === 0" class="muted">
      Where does your money come from? Add your job, freelance work, etc.
    </p>

    <ul class="rows">
      <li v-for="entry in month.income_entries" :key="entry.id" class="row">
        <div class="row-head">
          <span class="row-name">{{ entry.income_source_name }}</span>
          <ConfirmButton
            label="Remove"
            :prompt="`Remove ${entry.income_source_name}?`"
            confirm-label="Remove"
            @confirm="run(() => budget.archiveIncomeSource(entry.income_source_id))"
          />
        </div>
        <div class="row-amounts">
          <div class="amount-field">
            <span class="amount-label">Expected</span>
            <EditableAmount
              :value="entry.expected_amount"
              :label="`${entry.income_source_name} expected amount`"
              @save="
                (value) =>
                  run(() =>
                    budget.updateIncomeSource(entry.income_source_id, { expected_amount: value }),
                  )
              "
            />
          </div>
          <div class="amount-field">
            <span class="amount-label">Received</span>
            <EditableAmount
              :value="entry.real_amount"
              :label="`${entry.income_source_name} received amount`"
              placeholder="Not yet"
              allow-empty
              @save="(value) => run(() => budget.setRealIncome(entry.id, value))"
            />
          </div>
        </div>
        <div v-if="hasDifference(entry)" class="difference">
          <span><MoneyText :amount="entry.difference" signed /> compared to expected.</span>
          <button
            type="button"
            class="link"
            @click="
              run(() =>
                budget.updateIncomeSource(entry.income_source_id, {
                  expected_amount: entry.real_amount,
                }),
              )
            "
          >
            Make <MoneyText :amount="entry.real_amount" /> the new expected amount
          </button>
        </div>
      </li>
    </ul>

    <form class="add-form" @submit.prevent="add">
      <input
        v-model="name"
        aria-label="New income name"
        placeholder="e.g. Main job"
        maxlength="50"
      />
      <input
        v-model="amount"
        aria-label="New income expected amount"
        placeholder="Amount"
        inputmode="decimal"
      />
      <button type="submit" :disabled="busy">Add income</button>
    </form>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
  </section>
</template>
