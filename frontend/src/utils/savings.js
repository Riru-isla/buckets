// "Paid from" choices: 'savings' (free savings), 'goal:<id>' (a savings goal)
// or another source like 'other'. Returns the API's payment fields.
export function paymentSource(choice) {
  if (!String(choice).startsWith('goal:')) return { source: choice }
  return { source: 'savings', savings_goal_id: Number(choice.slice(5)) }
}
