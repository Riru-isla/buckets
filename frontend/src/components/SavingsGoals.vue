<script setup>
import { reactive, ref } from 'vue'
import { useSavingsStore } from '@/stores/savings'
import { useAction } from '@/composables/useAction'
import { parseAmount, percentage } from '@/utils/money'
import ConfirmButton from './ConfirmButton.vue'
import MoneyText from './MoneyText.vue'

// Goals: parts of the savings fund set aside for something. Optional: free
// savings are fine on their own.
const savings = useSavingsStore()
const action = useAction()

const editingId = ref(null) // a goal's id, 'new', or null
const draft = reactive({ name: '', amount: '', target: '' })

function start(goal = null) {
  editingId.value = goal?.id ?? 'new'
  draft.name = goal?.name ?? ''
  draft.amount = goal && Number(goal.amount) > 0 ? goal.amount.replace('.', ',') : ''
  draft.target = goal?.target_amount?.replace('.', ',') ?? ''
  action.error.value = ''
}

function cancel() {
  editingId.value = null
}

// Empty amount = nothing set aside; empty target = no target.
function read() {
  const amount = draft.amount.trim() === '' ? '0.00' : parseAmount(draft.amount)
  const target = draft.target.trim() === '' ? '' : parseAmount(draft.target)
  if (!draft.name.trim()) return { problem: 'Give the goal a name' }
  if (amount === null) return { problem: 'Enter what to set aside, e.g. 500' }
  if (target === null) return { problem: 'Enter a target, e.g. 6000, or leave it empty' }
  return { goal: { name: draft.name.trim(), amount, target_amount: target } }
}

async function save() {
  const { goal, problem } = read()
  if (problem) {
    action.error.value = problem
    return
  }
  const id = editingId.value
  const done = await action.run(() =>
    id === 'new' ? savings.createGoal(goal) : savings.updateGoal(id, goal),
  )
  if (done) editingId.value = null
}

// Whole percent of the target already set aside.
function progress(goal) {
  return Math.round(percentage(goal.amount, goal.target_amount))
}

function remove(goal) {
  return action.run(() => savings.removeGoal(goal.id))
}
</script>

<template>
  <section class="card stack" aria-labelledby="goals-title">
    <h2 id="goals-title">Goals</h2>
    <p v-if="savings.goals.length === 0 && editingId !== 'new'" class="muted">
      Set part of your savings aside for something, like a trip or a new bike. Optional: what you
      don't set aside stays as free savings.
    </p>

    <ul v-if="savings.goals.length" class="goal-list">
      <li v-for="goal in savings.goals" :key="goal.id" class="goal">
        <template v-if="editingId !== goal.id">
          <div class="goal-head">
            <span class="goal-name">{{ goal.name }}</span>
            <MoneyText :amount="goal.amount" />
          </div>
          <template v-if="goal.target_amount">
            <div
              class="meter"
              role="progressbar"
              :aria-label="`${goal.name} progress`"
              aria-valuemin="0"
              aria-valuemax="100"
              :aria-valuenow="progress(goal)"
            >
              <span class="meter-spent" :style="{ width: `${progress(goal)}%` }"></span>
            </div>
            <p class="muted small-text goal-progress">
              of <MoneyText :amount="goal.target_amount" />
              <template v-if="Number(goal.remaining) > 0">
                · <MoneyText :amount="goal.remaining" /> to go</template
              >
              <template v-else> · reached</template>
            </p>
          </template>
          <div class="goal-actions">
            <button type="button" class="link" :disabled="action.busy.value" @click="start(goal)">
              Edit
            </button>
            <ConfirmButton
              label="Remove"
              prompt="Remove this goal? Its money goes back to free savings."
              confirm-label="Remove"
              @confirm="remove(goal)"
            />
          </div>
        </template>
        <template v-else>
          <form class="goal-form" @submit.prevent="save">
            <input v-model="draft.name" aria-label="Goal name" maxlength="50" />
            <input
              v-model="draft.amount"
              aria-label="Set aside"
              inputmode="decimal"
              placeholder="Set aside"
            />
            <input
              v-model="draft.target"
              aria-label="Target"
              inputmode="decimal"
              placeholder="Target (optional)"
            />
            <div class="goal-actions">
              <button type="submit" class="small" :disabled="action.busy.value">Save</button>
              <button type="button" class="small secondary" @click="cancel">Cancel</button>
            </div>
          </form>
        </template>
      </li>
    </ul>

    <form v-if="editingId === 'new'" class="goal-form" @submit.prevent="save">
      <input
        v-model="draft.name"
        aria-label="Goal name"
        placeholder="e.g. BMW 1300 GSA"
        maxlength="50"
      />
      <input
        v-model="draft.amount"
        aria-label="Set aside"
        inputmode="decimal"
        placeholder="Set aside now (optional)"
      />
      <input
        v-model="draft.target"
        aria-label="Target"
        inputmode="decimal"
        placeholder="Target (optional)"
      />
      <p class="muted small-text">
        Free to set aside: <MoneyText :amount="savings.free ?? '0.00'" />
      </p>
      <div class="goal-actions">
        <button type="submit" class="small" :disabled="action.busy.value">Create goal</button>
        <button type="button" class="small secondary" @click="cancel">Cancel</button>
      </div>
    </form>
    <div v-else-if="editingId === null">
      <button type="button" class="secondary small" @click="start()">New goal</button>
    </div>

    <p v-if="action.error.value" class="form-error" role="alert">{{ action.error.value }}</p>
  </section>
</template>
