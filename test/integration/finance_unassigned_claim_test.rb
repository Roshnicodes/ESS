require "test_helper"

# A claim that reached Finance before HR set the employee's Finance person (finance_approver_id nil)
# is shown to – and can be approved by – the Finance person set on the employee now, as well as PD Finance.
class FinanceUnassignedClaimTest < ActionDispatch::IntegrationTest
  include FinanceCodingTestHelper

  setup do
    @emp = user("1025"); @l1 = @emp.reporting_manager
    @emp.update!(l2_manager: nil, finance_approver: nil)
    t = @emp.tours.create!(send_now: true, from_date: Date.current - 5, to_date: Date.current - 4,
      tour_visits_attributes: [ { visit_date: Date.current - 5, place: "Sehore", planned_activity: "Mtg" } ])
    t.approve!(by: @l1, remark: "ok")
    @claim = with_tasks(TourClaim.build_for(t))
    @claim.claim_incidentals.build(expense_date: t.from_date, particular: "Tea", amount: 200)
    @claim.save!
    @claim.submit!(by: @emp)
    @claim.forward!(by: @l1, remark: "ok")
    assert @claim.reload.finance_pending?
    assert_nil @claim.finance_approver_id
    @fin = User.create!(emp_code: "FINX1", name: "Finance Person", password: "123456")
    @emp.update!(finance_approver: @fin)   # HR sets it afterwards
  end

  test "the employee's Finance person now sees the claim and can approve it" do
    assert_includes TourClaim.in_queue_of(@fin), @claim
    assert_includes TourClaim.in_queue_of(user("FIN001")), @claim, "PD Finance still sees it"
    refute_includes TourClaim.in_queue_of(user("AM001")), @claim
    sign_in @fin
    get approvals_claims_path
    assert_match approvals_claim_path(@claim), response.body
    get approvals_claim_path(@claim)
    assert_response :success, "the Review page opens (no 'not authorized')"
    assert_match "Finance – final approval", response.body
    get tour_path(@claim.tour)
    assert_response :success, "the History link opens too"
    coding = finance_mapping
    patch approve_approvals_claim_path(@claim), params: { remark: "ok", project_id: coding.project_id,
      budget_line_item_id: coding.budget_line_item_id, budget_line_item_code_id: coding.budget_line_item_code_id }
    assert @claim.reload.approved?, flash.to_h.inspect
  end
end
