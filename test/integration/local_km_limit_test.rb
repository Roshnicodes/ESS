require "test_helper"

# Local mileage: total KM shown under B. Local Travel; above 850 KM the employee must write why before sending.
class LocalKmLimitTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.zone.local(2026, 11, 3, 12)   # October still open (cutoff 5)
    @emp = user("1025")
    tour = Tour.new(user: @emp, tour_type: "local", general_description: "local"); tour.save!
    @claim = TourClaim.build_for(tour.reload)
    [ 500, 400 ].each_with_index do |km, i|
      @claim.claim_local_travels.build(travel_date: tour.from_date + i, place_from: "Office", place_to: "Field",
        travel_mode: mode("Public Transport"), kilometers: km, amount: 100, purpose: "Visit")
    end
    @claim.bank_account = @emp.bank_accounts.first
    @claim.helmet_declaration = true
    @claim.save!
  end

  test "900 KM cannot be sent without a reason; with a reason it goes, and the reason is shown" do
    assert_equal 900, @claim.total_km
    assert @claim.km_over_limit?
    assert_raises(ActiveRecord::RecordInvalid) { @claim.submit!(by: @emp) }
    assert @claim.reload.draft?

    sign_in @emp
    get edit_tour_claim_path(@claim.tour)
    assert_match "Why is the total KM above 850?", response.body
    assert_match %r{data-total-km>900\.0<}, response.body

    @claim.update!(km_excess_reason: "Two far villages visited twice")
    @claim.submit!(by: @emp)
    assert @claim.reload.submitted?

    sign_in @claim.l1_approver
    get approvals_claim_path(@claim)
    assert_match "Total KM", response.body
    assert_match "Total KM 900.0 is above the limit of 850 KM.", response.body
    assert_match "Two far villages visited twice", response.body
  end

  test "850 KM or less needs no reason" do
    @claim.claim_local_travels.last.update!(kilometers: 350)
    @claim.reload
    assert_equal 850, @claim.total_km
    refute @claim.km_over_limit?
    @claim.submit!(by: @emp)
    assert @claim.reload.submitted?
  end

  test "PD HR changes the limit; claims already sent keep the limit they were sent with" do
    @claim.update!(km_excess_reason: "Far villages")
    @claim.submit!(by: @emp)
    assert_equal 850, @claim.reload.km_limit

    sign_in user("HR001")
    get masters_claim_cutoff_rules_path
    assert_match "Local mileage KM limit", response.body
    patch km_limit_masters_claim_cutoff_rules_path, params: { km_limit: "abc" }
    assert_equal 850, TourClaim.local_km_limit, "not a number → refused"
    patch km_limit_masters_claim_cutoff_rules_path, params: { km_limit: "1000" }
    assert_equal 1000, TourClaim.local_km_limit

    assert @claim.reload.km_over_limit?, "the sent claim still uses 850"
    draft = TourClaim.new(claim_type: "local")
    assert_equal 1000, draft.km_limit_in_force

    sign_in @emp
    patch km_limit_masters_claim_cutoff_rules_path, params: { km_limit: "5" }
    assert_equal 1000, TourClaim.local_km_limit, "an employee cannot change it"
  end
end
