<script setup>
import { onMounted, ref } from 'vue'
import { useCatalogStore } from '@/stores/catalog'
import { useAction } from '@/composables/useAction'
import ConfirmButton from './ConfirmButton.vue'
import EditableText from './EditableText.vue'

const catalog = useCatalogStore()
const { busy, error, run } = useAction()
const name = ref('')

onMounted(() => run(() => catalog.loadTags()))

function used(count) {
  return count === 1 ? '1 expense' : `${count} expenses`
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
    <ul v-else class="rows compact">
      <li v-for="tag in catalog.tags" :key="tag.id" class="row-head">
        <span class="tag-name">
          <EditableText
            :value="tag.name"
            :label="`${tag.name} tag name`"
            :maxlength="30"
            @save="(value) => run(() => catalog.renameTag(tag.id, value))"
          />
          <span class="muted">{{ used(tag.expenses_count) }}</span>
        </span>
        <ConfirmButton
          label="Remove"
          :prompt="`Remove #${tag.name} from ${used(tag.expenses_count)}?`"
          confirm-label="Remove"
          @confirm="run(() => catalog.deleteTag(tag.id))"
        />
      </li>
    </ul>

    <form class="add-form" @submit.prevent="add">
      <input v-model="name" aria-label="New tag name" placeholder="e.g. holidays" maxlength="30" />
      <button type="submit" :disabled="busy">Add tag</button>
    </form>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
  </section>
</template>
