<script setup>
import { RouterLink, RouterView } from 'vue-router'
import { useAuthStore } from '@/stores/auth'

const auth = useAuthStore()
</script>

<template>
  <nav v-if="auth.isAuthenticated" class="topbar" aria-label="Main">
    <RouterLink to="/" class="brand">Buckets</RouterLink>
    <div class="nav-links">
      <RouterLink to="/">This month</RouterLink>
      <RouterLink to="/settings">Settings</RouterLink>
    </div>
  </nav>
  <RouterView />
</template>
