<script setup>
import { ref } from 'vue'
import { RouterLink, useRoute, useRouter } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import { useAction } from '@/composables/useAction'
import { safeRedirect } from '@/router/redirect'

const auth = useAuthStore()
const route = useRoute()
const router = useRouter()
const { busy, error, run } = useAction()

const email = ref('')
const password = ref('')

async function submit() {
  const ok = await run(() => auth.login(email.value, password.value))
  if (ok) router.push(safeRedirect(route.query.redirect))
}
</script>

<template>
  <main class="page auth-page">
    <h1 class="brand-title">Buckets</h1>
    <p class="muted">Split your income into buckets and see where it goes.</p>

    <form class="card stack" @submit.prevent="submit">
      <h2>Log in</h2>
      <label>
        Email
        <input v-model="email" type="email" autocomplete="email" required />
      </label>
      <label>
        Password
        <input v-model="password" type="password" autocomplete="current-password" required />
      </label>
      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <button type="submit" :disabled="busy">Log in</button>
    </form>

    <p class="center">New here? <RouterLink to="/register">Create an account</RouterLink></p>
  </main>
</template>
