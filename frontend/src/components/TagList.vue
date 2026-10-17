<script setup>
import { onMounted, ref } from 'vue'
import { useCatalogStore } from '@/stores/catalog'
import { useAction } from '@/composables/useAction'
import { bucketClass } from '@/utils/colors'
import { shortDate } from '@/utils/dates'
import ConfirmButton from './ConfirmButton.vue'
import EditableText from './EditableText.vue'
import MoneyText from './MoneyText.vue'

const catalog = useCatalogStore()
const { busy, error, run } = useAction()
const name = ref('')

// The tag whose expenses are shown (one at a time), and those expenses.
const openTagId = ref(null)
const openExpenses = ref([])
const loadingExpenses = useAction()

onMounted(() => run(() => catalog.loadTags()))

function used(count) {
  return count === 1 ? '1 expense' : `${count} expenses`
}

async function toggle(tag) {
  if (openTagId.value === tag.id) {
    openTagId.value = null
    return
  }
  openTagId.value = tag.id
  openExpenses.value = []
  await loadingExpenses.run(async () => (openExpenses.value = await catalog.tagExpenses(tag.id)))
}

async function add() {
  if (!name.value.trim()) {
    error.value = 'Give the tag a name.'
    return
  }
  if (await run(() => catalog.createTag(name.value.trim()))) name.value = ''
}
</script>

<template>
  <section class="card" aria-labelledby="tags-title">
    <h2 id="tags-title">Tags</h2>
    <p class="muted">
      Your own labels on top of categories, like #warhammer or #holidays. Renaming a tag to an
      existing name merges them.
    </p>

    <p v-if="catalog.tags.length === 0" class="muted">
      No tags yet. Add them when you log an expense.
    </p>
    <ul v-else class="rows compact tag-rows">
      <li v-for="tag in catalog.tags" :key="tag.id" class="tag-row">
        <div class="row-head">
          <span class="tag-name">
            <EditableText
              :value="tag.name"
              :label="`${tag.name} tag name`"
              :maxlength="30"
              @save="(value) => run(() => catalog.renameTag(tag.id, value))"
            />
            <button
              type="button"
              class="link tag-count"
              :aria-expanded="openTagId === tag.id ? 'true' : 'false'"
              :aria-label="`Show the ${used(tag.expenses_count)} tagged #${tag.name}`"
              @click="toggle(tag)"
            >
              {{ used(tag.expenses_count) }}
            </button>
          </span>
          <ConfirmButton
            label="Remove"
            :prompt="`Remove #${tag.name} from ${used(tag.expenses_count)}?`"
            confirm-label="Remove"
            @confirm="run(() => catalog.deleteTag(tag.id))"
          />
        </div>

        <div v-if="openTagId === tag.id" class="tag-expenses">
          <p v-if="loadingExpenses.error.value" class="form-error" role="alert">
            {{ loadingExpenses.error.value }}
          </p>
          <p v-else-if="loadingExpenses.busy.value" class="muted">Loading…</p>
          <p v-else-if="openExpenses.length === 0" class="muted">No expenses have this tag yet.</p>
          <ul v-else class="expense-list">
            <li
              v-for="expense in openExpenses"
              :key="expense.id"
              class="expense-row colored-row"
              :class="[expense.status, bucketClass(expense.bucket_color)]"
            >
              <span class="expense-main">
                <span class="expense-description">{{ expense.description }}</span>
                <span class="expense-meta">
                  {{ expense.bucket_name }} · {{ expense.category_name }} ·
                  {{ expense.spent_on ? shortDate(expense.spent_on) : 'expected' }}
                </span>
              </span>
              <span class="expense-side"><MoneyText :amount="expense.amount" /></span>
            </li>
          </ul>
        </div>
      </li>
    </ul>

    <form class="add-form" @submit.prevent="add">
      <input v-model="name" aria-label="New tag name" placeholder="e.g. holidays" maxlength="30" />
      <button type="submit" :disabled="busy">Add tag</button>
    </form>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
  </section>
</template>
