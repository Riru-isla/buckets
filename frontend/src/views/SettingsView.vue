<script setup>
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { api } from '@/api/client'
import { useAuthStore } from '@/stores/auth'
import { useAction } from '@/composables/useAction'
import CategoryList from '@/components/CategoryList.vue'
import ConfirmButton from '@/components/ConfirmButton.vue'
import TagList from '@/components/TagList.vue'

const CURRENCY_SYMBOLS = ['€', '£', '$', '¥']

const auth = useAuthStore()
const router = useRouter()

const profile = useAction()
const displayName = ref(auth.user.display_name)
const currency = ref(auth.user.currency_symbol)
const profileSaved = ref(false)

const householdAction = useAction()
const household = ref(null)
const householdName = ref('')

onMounted(() =>
  householdAction.run(async () => {
    household.value = (await api.get('/household')).household
    householdName.value = household.value.name
  }),
)

async function saveProfile() {
  profileSaved.value = await profile.run(() =>
    auth.updateProfile({ display_name: displayName.value, currency_symbol: currency.value }),
  )
}

function renameHousehold() {
  return householdAction.run(async () => {
    household.value = (await api.patch('/household', { name: householdName.value })).household
  })
}

function regenerateInviteCode() {
  return householdAction.run(async () => {
    household.value = (await api.post('/household/invite_code')).household
  })
}

async function logout() {
  await auth.logout()
  router.push('/login')
}
</script>

<template>
  <main class="page">
    <header class="page-header">
      <h1>Settings</h1>
    </header>

    <form class="card stack" aria-labelledby="profile-title" @submit.prevent="saveProfile">
      <h2 id="profile-title">You</h2>
      <label>
        Name
        <input v-model="displayName" required maxlength="50" @input="profileSaved = false" />
      </label>
      <label>
        Currency symbol
        <select v-model="currency" @change="profileSaved = false">
          <option v-for="symbol in CURRENCY_SYMBOLS" :key="symbol" :value="symbol">
            {{ symbol }}
          </option>
        </select>
        <small class="muted">Only changes how amounts are shown, nothing is converted.</small>
      </label>
      <p v-if="profile.error.value" class="form-error" role="alert">{{ profile.error.value }}</p>
      <p v-if="profileSaved" class="success" role="status">Saved.</p>
      <button type="submit" :disabled="profile.busy.value">Save</button>
    </form>

    <section class="card stack" aria-labelledby="household-title">
      <h2 id="household-title">Household</h2>
      <p v-if="householdAction.error.value" class="form-error" role="alert">
        {{ householdAction.error.value }}
      </p>

      <template v-if="household">
        <form v-if="auth.user.role === 'owner'" class="add-form" @submit.prevent="renameHousehold">
          <input v-model="householdName" aria-label="Household name" required maxlength="100" />
          <button type="submit">Rename</button>
        </form>
        <p v-else class="row-name">{{ household.name }}</p>

        <div v-if="household.invite_code" class="invite">
          <p>
            Invite code: <strong class="code">{{ household.invite_code }}</strong>
          </p>
          <p class="muted">
            Share it with someone so they can join this household when they register.
          </p>
          <ConfirmButton
            label="Get a new code"
            prompt="The current code will stop working."
            confirm-label="New code"
            :danger="false"
            @confirm="regenerateInviteCode"
          />
        </div>

        <h3>Members</h3>
        <ul class="members">
          <li v-for="member in household.members" :key="member.id">
            {{ member.display_name }} <span class="tag">{{ member.role }}</span>
          </li>
        </ul>
      </template>
    </section>

    <CategoryList />
    <TagList />

    <button type="button" class="secondary full" @click="logout">Log out</button>
  </main>
</template>
