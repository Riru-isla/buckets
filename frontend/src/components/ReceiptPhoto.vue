<script setup>
import { onMounted, ref } from 'vue'
import { useReceiptsStore } from '@/stores/receipts'

// A receipt's photo, loaded with the login (a plain <img src> can't send it).
const props = defineProps({
  id: { type: Number, required: true },
})

const receipts = useReceiptsStore()
const src = ref(null)
const failed = ref(false)

onMounted(async () => {
  try {
    src.value = await receipts.photoUrl(props.id)
  } catch {
    failed.value = true
  }
})
</script>

<template>
  <img v-if="src" class="receipt-photo" :src="src" alt="Receipt photo" />
  <span v-else class="receipt-photo placeholder muted small-text">
    {{ failed ? "Couldn't load the photo" : 'Loading photo…' }}
  </span>
</template>
