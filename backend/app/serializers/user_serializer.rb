module UserSerializer
  def self.call(user)
    {
      id: user.id,
      email: user.email,
      display_name: user.display_name,
      currency_symbol: user.currency_symbol,
      role: user.role,
      household_id: user.household_id
    }
  end
end
