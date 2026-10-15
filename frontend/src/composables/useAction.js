import { ref } from 'vue'

// Wraps an async action with busy/error state for the UI.
export function useAction() {
  const busy = ref(false)
  const error = ref('')

  async function run(action) {
    busy.value = true
    error.value = ''
    try {
      await action()
      return true
    } catch (e) {
      error.value = e.message
      return false
    } finally {
      busy.value = false
    }
  }

  return { busy, error, run }
}
