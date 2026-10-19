import { createRouter, createWebHistory } from 'vue-router'
import { setSessionExpiredHandler } from '@/api/client'
import { useAuthStore } from '@/stores/auth'
import BucketView from '@/views/BucketView.vue'
import CloseMonthView from '@/views/CloseMonthView.vue'
import ExpenseFormView from '@/views/ExpenseFormView.vue'
import HomeView from '@/views/HomeView.vue'
import InsightsView from '@/views/InsightsView.vue'
import LoginView from '@/views/LoginView.vue'
import PlanView from '@/views/PlanView.vue'
import PurchaseFormView from '@/views/PurchaseFormView.vue'
import PurchasesView from '@/views/PurchasesView.vue'
import PurchaseView from '@/views/PurchaseView.vue'
import RegisterView from '@/views/RegisterView.vue'
import ReceiptsView from '@/views/ReceiptsView.vue'
import SavingsView from '@/views/SavingsView.vue'
import SettingsView from '@/views/SettingsView.vue'

export const routes = [
  { path: '/', name: 'home', component: HomeView, meta: { requiresAuth: true } },
  { path: '/buckets/:id', name: 'bucket', component: BucketView, meta: { requiresAuth: true } },
  {
    path: '/expenses/new',
    name: 'new-expense',
    component: ExpenseFormView,
    meta: { requiresAuth: true },
  },
  {
    path: '/expenses/:id',
    name: 'expense',
    component: ExpenseFormView,
    meta: { requiresAuth: true },
  },
  { path: '/plan', name: 'plan', component: PlanView, meta: { requiresAuth: true } },
  {
    path: '/months/:id/close',
    name: 'close-month',
    component: CloseMonthView,
    meta: { requiresAuth: true },
  },
  { path: '/insights', name: 'insights', component: InsightsView, meta: { requiresAuth: true } },
  { path: '/savings', name: 'savings', component: SavingsView, meta: { requiresAuth: true } },
  { path: '/purchases', name: 'purchases', component: PurchasesView, meta: { requiresAuth: true } },
  {
    path: '/purchases/new',
    name: 'new-purchase',
    component: PurchaseFormView,
    meta: { requiresAuth: true },
  },
  {
    path: '/purchases/:id',
    name: 'purchase',
    component: PurchaseView,
    meta: { requiresAuth: true },
  },
  { path: '/receipts', name: 'receipts', component: ReceiptsView, meta: { requiresAuth: true } },
  { path: '/settings', name: 'settings', component: SettingsView, meta: { requiresAuth: true } },
  { path: '/login', name: 'login', component: LoginView, meta: { guestOnly: true } },
  { path: '/register', name: 'register', component: RegisterView, meta: { guestOnly: true } },
  { path: '/:pathMatch(.*)*', redirect: '/' },
]

export async function authGuard(to) {
  const auth = useAuthStore()
  await auth.restore()
  if (to.meta.requiresAuth && !auth.isAuthenticated)
    return { name: 'login', query: { redirect: to.fullPath } }
  if (to.meta.guestOnly && auth.isAuthenticated) return { name: 'home' }
}

// When the refresh token is rejected, drop the session and go to login.
export function setupSessionExpiry(router) {
  setSessionExpiredHandler(() => {
    useAuthStore().expire()
    router.push({ name: 'login' })
  })
}

export function createAppRouter(history = createWebHistory(import.meta.env.BASE_URL)) {
  // Each page starts at the top, like a normal website.
  const router = createRouter({ history, routes, scrollBehavior: () => ({ top: 0 }) })
  router.beforeEach(authGuard)
  setupSessionExpiry(router)
  return router
}
