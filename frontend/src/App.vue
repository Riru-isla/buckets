<script setup>
import { computed, watch } from 'vue'
import { RouterLink, RouterView, useRoute } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import { useAssistantStore } from '@/stores/assistant'
import { useReceiptsStore } from '@/stores/receipts'
import AssistantPanel from '@/components/AssistantPanel.vue'

const auth = useAuthStore()
const assistant = useAssistantStore()
const receipts = useReceiptsStore()
const route = useRoute()

// The menu shows how many receipts wait for a review.
watch(
  () => auth.isAuthenticated,
  (signedIn) => {
    if (signedIn) loadReceipts()
  },
  { immediate: true },
)

async function loadReceipts() {
  try {
    await receipts.load()
  } catch {
    // Only the count is missing; the Receipts page shows any error.
  }
}

// Home has an add button per bucket panel, and the form doesn't need one.
const showQuickAdd = computed(
  () => auth.isAuthenticated && route.path !== '/' && !route.path.startsWith('/expenses'),
)
</script>

<template>
  <nav v-if="auth.isAuthenticated" class="topbar" aria-label="Main">
    <RouterLink to="/" class="brand">Buckets</RouterLink>
    <div class="nav-links">
      <RouterLink to="/">This month</RouterLink>
      <RouterLink to="/plan">Plan</RouterLink>
      <RouterLink to="/insights">Insights</RouterLink>
      <RouterLink to="/savings">Savings</RouterLink>
      <RouterLink to="/purchases">Purchases</RouterLink>
      <RouterLink to="/receipts">
        Receipts<span v-if="receipts.toReview" class="nav-count" aria-label="to review">{{
          receipts.toReview
        }}</span>
      </RouterLink>
      <RouterLink to="/settings">Settings</RouterLink>
    </div>
  </nav>
  <RouterView />
  <template v-if="auth.isAuthenticated">
    <AssistantPanel />
    <div class="fab-row">
      <button
        type="button"
        class="fab fab-assistant"
        aria-controls="assistant-panel"
        :aria-expanded="assistant.open"
        @click="assistant.toggle()"
      >
        ✦ Ask AI
      </button>
      <RouterLink v-if="showQuickAdd" to="/expenses/new" class="fab">+ Expense</RouterLink>
    </div>
  </template>
</template>
