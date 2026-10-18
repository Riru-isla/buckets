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

// What's open: { kind: 'new' }, { kind: 'edit', id } or { kind: 'add' | 'remove', id }.
const open = ref(null)
const draft = reactive({ name: '', amount: '', target: '' })

function isOpen(kind, goal) {
  return open.value?.kind === kind && open.value.id === goal.id
}

function start(kind, goal = null) {
  open.value = { kind, id: goal?.id }
  draft.name = goal?.name ?? ''
  draft.amount = ''
  draft.target = goal?.target_amount?.replace('.', ',') ?? ''
  action.error.value = ''
}

function close() {
  open.value = null
}

// Whole percent of the target already set aside.
function progress(goal) {
  return Math.round(percentage(goal.amount, goal.target_amount))
}

// Empty target = no target. Returns null (with the error shown) when invalid.
function readTarget() {
  if (draft.target.trim() === '') return ''
  return parseAmount(draft.target) ?? fail('Enter a target, e.g. 6000, or leave it empty')
}

function fail(message) {
  action.error.value = message
  return null
}

async function run(task) {
  if (await action.run(task)) close()
}

function create() {
  if (!draft.name.trim()) return fail('Give the goal a name')
  const amount = draft.amount.trim() === '' ? '0.00' : parseAmount(draft.amount)
  if (amount === null) return fail('Enter what to set aside, e.g. 500')
  const target = readTarget()
  if (target === null) return
  return run(() => savings.createGoal({ name: draft.name.trim(), amount, target_amount: target }))
}

function update(goal) {
  if (!draft.name.trim()) return fail('Give the goal a name')
  const target = readTarget()
  if (target === null) return
  return run(() => savings.updateGoal(goal.id, { name: draft.name.trim(), target_amount: target }))
}

function move(goal, direction) {
  const amount = parseAmount(draft.amount)
  if (amount === null || Number(amount) === 0) return fail('Enter an amount, e.g. 300')
  return run(() => savings.moveGoal(goal.id, direction, amount))
}

function remove(goal) {
  return action.run(() => savings.removeGoal(goal.id))
}
</script>

<template>
  <section class="card stack" aria-labelledby="goals-title">
    <h2 id="goals-title">Goals</h2>
    <p v-if="savings.goals.length === 0 && open?.kind !== 'new'" class="muted">
      Set part of your savings aside for something, like a trip or a new bike. Optional: what you
      don't set aside stays as free savings.
    </p>

    <ul v-if="savings.goals.length" class="goal-list">
      <li v-for="goal in savings.goals" :key="goal.id" class="goal">
        <form v-if="isOpen('edit', goal)" class="goal-form" @submit.prevent="update(goal)">
          <label>
            Name
            <input v-model="draft.name" maxlength="50" />
          </label>
          <label>
            Target <span class="muted">(optional)</span>
            <input v-model="draft.target" inputmode="decimal" placeholder="e.g. 6000" />
          </label>
          <div class="goal-actions">
            <button type="submit" class="small" :disabled="action.busy.value">Save</button>
            <button type="button" class="small secondary" @click="close">Cancel</button>
          </div>
        </form>

        <template v-else>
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

          <form
            v-if="isOpen('add', goal) || isOpen('remove', goal)"
            class="goal-move"
            @submit.prevent="move(goal, open.kind)"
          >
            <label>
              {{ open.kind === 'add' ? `Add to ${goal.name}` : `Take out of ${goal.name}` }}
              <input
                v-model="draft.amount"
                inputmode="decimal"
                autocomplete="off"
                placeholder="Amount"
              />
            </label>
            <p class="muted small-text">
              <template v-if="open.kind === 'add'">
                From free savings: <MoneyText :amount="savings.free ?? '0.00'" /> available
              </template>
              <template v-else>
                Back to free savings: up to <MoneyText :amount="goal.amount" />
              </template>
            </p>
            <div class="goal-actions">
              <button type="submit" class="small" :disabled="action.busy.value">
                {{ open.kind === 'add' ? 'Add' : 'Take out' }}
              </button>
              <button type="button" class="small secondary" @click="close">Cancel</button>
            </div>
          </form>
          <div v-else class="goal-actions">
            <span class="goal-money">
              <button type="button" class="link" @click="start('add', goal)">Add money</button>
              <span class="separator" aria-hidden="true">|</span>
              <button type="button" class="link" @click="start('remove', goal)">
                Take money out
              </button>
            </span>
            <span class="goal-manage">
              <button type="button" class="link muted-link" @click="start('edit', goal)">
                Edit
              </button>
              <ConfirmButton
                label="Remove"
                prompt="Remove this goal? Its money goes back to free savings."
                confirm-label="Remove"
                @confirm="remove(goal)"
              />
            </span>
          </div>
        </template>
      </li>
    </ul>

    <form v-if="open?.kind === 'new'" class="goal-form" @submit.prevent="create">
      <label>
        Name
        <input v-model="draft.name" placeholder="e.g. BMW 1300 GSA" maxlength="50" />
      </label>
      <label>
        Set aside now <span class="muted">(optional)</span>
        <input v-model="draft.amount" inputmode="decimal" placeholder="e.g. 500" />
      </label>
      <label>
        Target <span class="muted">(optional)</span>
        <input v-model="draft.target" inputmode="decimal" placeholder="e.g. 6000" />
      </label>
      <p class="muted small-text">
        Free to set aside: <MoneyText :amount="savings.free ?? '0.00'" />
      </p>
      <div class="goal-actions">
        <button type="submit" class="small" :disabled="action.busy.value">Create goal</button>
        <button type="button" class="small secondary" @click="close">Cancel</button>
      </div>
    </form>
    <div v-else-if="open === null">
      <button type="button" class="secondary small" @click="start('new')">New goal</button>
    </div>

    <p v-if="action.error.value" class="form-error" role="alert">{{ action.error.value }}</p>
  </section>
</template>
