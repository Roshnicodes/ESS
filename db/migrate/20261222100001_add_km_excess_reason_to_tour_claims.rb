# Local mileage: total KM above the limit needs the employee's reason before the claim is sent.
# The limit is a setting (PD HR, default 850); the limit in force when the claim is sent is kept on
# the claim, so a later change of the setting never alters claims already sent.
class AddKmExcessReasonToTourClaims < ActiveRecord::Migration[8.1]
  def change
    add_column :tour_claims, :km_excess_reason, :text
    add_column :tour_claims, :km_limit, :integer
  end
end
