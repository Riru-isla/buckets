<script setup>
import { onMounted, onUnmounted } from 'vue'
import { RouterLink } from 'vue-router'
import { useReceiptsStore } from '@/stores/receipts'
import { useAction } from '@/composables/useAction'
import { shortDate } from '@/utils/dates'
import ConfirmButton from '@/components/ConfirmButton.vue'
import MoneyText from '@/components/MoneyText.vue'
import ReceiptPhoto from '@/components/ReceiptPhoto.vue'

const POLL_MS = 5000
const STATUSES = {
  reading: 'Reading…',
  to_review: 'To review',
  accepted: 'Added',
  rejected: 'Rejected',
  failed: "Couldn't read it",
}

const receipts = useReceiptsStore()
const loading = useAction()
const action = useAction()
let timer = null

onMounted(async () => {
  await loading.run(() => receipts.load())
  // While some are being read, check again every few seconds.
  timer = setInterval(refresh, POLL_MS)
})

onUnmounted(() => clearInterval(timer))

// Checks again only while some are being read; a failed check waits for the next.
async function refresh() {
  if (!receipts.reading) return
  try {
    await receipts.load()
  } catch {
    // Tried again in a few seconds.
  }
}

async function upload(event) {
  const [file] = event.target.files
  if (!file) return
  await action.run(() => receipts.upload(file))
  event.target.value = ''
}
</script>

<template>
  <main class="page">
    <header class="page-header">
      <p class="eyebrow">Receipts</p>
      <h1>Receipts</h1>
      <p class="muted">
        Take a photo of a receipt: the AI reads it and proposes the expense. Nothing is added until
        you review it and save.
      </p>
    </header>

    <section class="card stack">
      <label class="button-link primary receipt-add">
        📷 Add a receipt photo
        <input
          type="file"
          accept="image/*"
          capture="environment"
          class="visually-hidden"
          :disabled="action.busy.value"
          @change="upload"
        />
      </label>
      <p v-if="action.busy.value" class="muted small-text" role="status">Uploading…</p>
      <p v-if="action.error.value" class="form-error" role="alert">{{ action.error.value }}</p>
    </section>

    <p v-if="loading.error.value" class="form-error" role="alert">
      Couldn't load your receipts: {{ loading.error.value }}
    </p>
    <p v-else-if="receipts.list.length === 0 && !loading.busy.value" class="muted">
      No receipts yet.
    </p>

    <template v-else>
      <ul v-if="receipts.open.length" class="receipt-list">
        <li
          v-for="receipt in receipts.open"
          :key="receipt.id"
          class="card receipt"
          :class="receipt.status"
        >
          <ReceiptPhoto :id="receipt.id" />
          <div class="receipt-body">
            <p class="receipt-status">
              {{ STATUSES[receipt.status] }}
              <span class="muted small-text"
                >· {{ shortDate(receipt.created_at.slice(0, 10)) }}</span
              >
            </p>
            <p v-if="receipt.proposal" class="receipt-proposal">
              <strong>{{ receipt.proposal.description }}</strong>
              · <MoneyText :amount="receipt.proposal.amount" />
              <template v-if="receipt.proposal.spent_on">
                · {{ shortDate(receipt.proposal.spent_on) }}</template
              >
            </p>
            <p v-if="receipt.status === 'failed'" class="muted small-text">{{ receipt.error }}</p>
            <p v-if="receipt.model" class="muted small-text">Read by {{ receipt.model }}</p>

            <p v-if="receipt.stuck" class="muted small-text">
              This is taking longer than usual: the reading may have stopped.
            </p>
            <div v-if="receipt.status !== 'reading' || receipt.stuck" class="receipt-actions">
              <RouterLink
                v-if="receipt.status !== 'reading'"
                class="button-link primary small"
                :to="`/expenses/new?receipt=${receipt.id}`"
              >
                {{ receipt.status === 'to_review' ? 'Review' : 'Add by hand' }}
              </RouterLink>
              <button
                v-if="receipt.status === 'failed' || receipt.stuck"
                type="button"
                class="secondary small"
                :disabled="action.busy.value"
                @click="action.run(() => receipts.readAgain(receipt.id))"
              >
                Try again
              </button>
              <ConfirmButton
                label="Reject"
                prompt="Reject this receipt? No expense is added."
                confirm-label="Reject"
                @confirm="action.run(() => receipts.reject(receipt.id))"
              />
            </div>
          </div>
        </li>
      </ul>
      <p v-else class="muted">Nothing to review.</p>

      <details v-if="receipts.history.length" class="receipt-history">
        <summary>History ({{ receipts.history.length }})</summary>
        <ul class="receipt-list">
          <li
            v-for="receipt in receipts.history"
            :key="receipt.id"
            class="card receipt"
            :class="receipt.status"
          >
            <ReceiptPhoto :id="receipt.id" />
            <div class="receipt-body">
              <p class="receipt-status">
                {{ STATUSES[receipt.status] }}
                <span class="muted small-text"
                  >· {{ shortDate(receipt.created_at.slice(0, 10)) }}</span
                >
              </p>
              <p v-if="receipt.proposal" class="receipt-proposal">
                <strong>{{ receipt.proposal.description }}</strong>
                · <MoneyText :amount="receipt.proposal.amount" />
              </p>
              <template v-if="receipt.status === 'rejected'">
                <p v-if="receipt.deleted_on" class="muted small-text">
                  Deleted for good on {{ shortDate(receipt.deleted_on) }}.
                </p>
                <div class="receipt-actions">
                  <button
                    type="button"
                    class="secondary small"
                    :disabled="action.busy.value"
                    @click="action.run(() => receipts.restore(receipt.id))"
                  >
                    Undo
                  </button>
                  <ConfirmButton
                    label="Delete now"
                    prompt="Delete this receipt and its photo for good?"
                    confirm-label="Delete"
                    @confirm="action.run(() => receipts.remove(receipt.id))"
                  />
                </div>
              </template>
            </div>
          </li>
        </ul>
      </details>
    </template>
  </main>
</template>
