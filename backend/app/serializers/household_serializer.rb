module HouseholdSerializer
  def self.call(household, viewer:)
    {
      id: household.id,
      name: household.name,
      # Only the owner can see/share the invite code.
      invite_code: (household.invite_code if viewer.owner?),
      members: household.users.order(:created_at).map do |u|
        { id: u.id, display_name: u.display_name, role: u.role }
      end
    }
  end
end
