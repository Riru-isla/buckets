# Validates that the referenced records belong to the same household as the
# record itself, e.g. an expense can't point at another household's bucket.
module HouseholdScopedReferences
  extend ActiveSupport::Concern

  class_methods do
    def validates_same_household(*associations)
      validate do
        associations.each do |name|
          record = public_send(name)
          next if record.nil? || household_id.nil? || record.household_id == household_id

          errors.add(name, "must belong to your household")
        end
      end
    end
  end
end
