<script setup>
import { ref } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import { useAction } from '@/composables/useAction'

const auth = useAuthStore()
const router = useRouter()
const { busy, error, run } = useAction()

const mode = ref('create') // "create" a household or "join" one with an invite code
const displayName = ref('')
const email = ref('')
const password = ref('')
const householdName = ref('')
const inviteCode = ref('')

async function submit() {
  const payload = { display_name: displayName.value, email: email.value, password: password.value }
  if (mode.value === 'join') {
    payload.invite_code = inviteCode.value
  } else if (householdName.value.trim()) {
    payload.household_name = householdName.value.trim()
  }
  const ok = await run(() => auth.register(payload))
  if (ok) router.push('/')
}
</script>

<template>
  <main class="page auth-page">
    <h1 class="brand-title">Buckets</h1>

    <form class="card stack" @submit.prevent="submit">
      <h2>Create your account</h2>
      <label>
        Your name
        <input v-model="displayName" autocomplete="given-name" required maxlength="50" />
      </label>
      <label>
        Email
        <input v-model="email" type="email" autocomplete="email" required />
      </label>
      <label>
        Password
        <input
          v-model="password"
          type="password"
          autocomplete="new-password"
          minlength="8"
          required
        />
        <small class="muted">At least 8 characters.</small>
      </label>

      <fieldset class="choice">
        <legend>Household</legend>
        <label class="inline">
          <input v-model="mode" type="radio" value="create" />
          Start a new household
        </label>
        <label class="inline">
          <input v-model="mode" type="radio" value="join" />
          Join with an invite code
        </label>
      </fieldset>

      <label v-if="mode === 'create'">
        Household name <span class="muted">(optional)</span>
        <input v-model="householdName" maxlength="100" placeholder="e.g. Home" />
      </label>
      <label v-else>
        Invite code
        <input v-model="inviteCode" autocapitalize="characters" autocomplete="off" required />
      </label>

      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <button type="submit" :disabled="busy">Create account</button>
    </form>

    <p class="center">Already have an account? <RouterLink to="/login">Log in</RouterLink></p>
  </main>
</template>
