import { defineStore } from 'pinia'
import { api } from '@/api/client'

// The insights report for one month, plus the months that can be browsed.
export const useInsightsStore = defineStore('insights', {
  state: () => ({ report: null, months: [] }),

  actions: {
    // monthId: null for the open month
    async load(monthId = null) {
      const query = monthId ? `?month_id=${monthId}` : ''
      const [report, months] = await Promise.all([api.get(`/insights${query}`), api.get('/months')])
      this.report = report.insights
      this.months = months.months
    },
  },
})
