import { defineStore } from 'pinia'
import { api } from '@/api/client'

// The household's savings fund: stored balance, the goals part of it is set
// aside for (the rest is free), and its history.
export const useSavingsStore = defineStore('savings', {
  state: () => ({ balance: null, setAside: '0.00', free: null, goals: [], movements: [] }),

  actions: {
    async load() {
      this.apply(await api.get('/savings'))
    },

    // amount is positive; the kind decides the direction. With goalId the money
    // goes into that goal or comes out of it; without, it's free savings.
    async deposit(amount, description, goalId = null) {
      this.apply(
        await api.post('/savings/movements', movement('deposit', amount, description, goalId)),
      )
    },

    async withdraw(amount, description, goalId = null) {
      this.apply(
        await api.post('/savings/movements', movement('withdrawal', amount, description, goalId)),
      )
    },

    // goal: { name, amount (set aside), target_amount }
    async createGoal(goal) {
      this.apply(await api.post('/savings/goals', goal))
    },

    async updateGoal(id, changes) {
      this.apply(await api.patch(`/savings/goals/${id}`, changes))
    },

    // Moves money from free savings into a goal ('add') or back out of it ('remove').
    async moveGoal(id, direction, amount) {
      this.apply(await api.post(`/savings/goals/${id}/move`, { direction, amount }))
    },

    // Archives it: its money goes back to free savings.
    async removeGoal(id) {
      this.apply(await api.delete(`/savings/goals/${id}`))
    },

    apply({ balance, set_aside, free, goals, movements }) {
      this.balance = balance
      this.setAside = set_aside
      this.free = free
      this.goals = goals
      this.movements = movements
    },
  },
})

function movement(kind, amount, description, goalId) {
  return { kind, amount, description, ...(goalId && { savings_goal_id: goalId }) }
}
