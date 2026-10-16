<script setup>
import { onMounted, ref } from 'vue'
import { useCatalogStore } from '@/stores/catalog'
import { useAction } from '@/composables/useAction'
import ConfirmButton from './ConfirmButton.vue'
import EditableText from './EditableText.vue'

const catalog = useCatalogStore()
const { busy, error, run } = useAction()
const name = ref('')

onMounted(() => run(() => catalog.loadCategories()))

async function add() {
  if (!name.value.trim()) {
    error.value = 'Give the category a name.'
    return
  }
  if (await run(() => catalog.createCategory(name.value.trim()))) name.value = ''
}
</script>

<template>
  <section class="card" aria-labelledby="categories-title">
    <h2 id="categories-title">Categories</h2>
    <p class="muted">Every expense gets one category. They show where your money goes over time.</p>

    <ul class="rows compact">
      <li v-for="category in catalog.categories" :key="category.id" class="row-head">
        <EditableText
          :value="category.name"
          :label="`${category.name} name`"
          @save="(value) => run(() => catalog.renameCategory(category.id, value))"
        />
        <ConfirmButton
          label="Remove"
          :prompt="`Remove ${category.name}?`"
          confirm-label="Remove"
          @confirm="run(() => catalog.archiveCategory(category.id))"
        />
      </li>
    </ul>

    <form class="add-form" @submit.prevent="add">
      <input v-model="name" aria-label="New category name" placeholder="e.g. Pets" maxlength="50" />
      <button type="submit" :disabled="busy">Add category</button>
    </form>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
  </section>
</template>
