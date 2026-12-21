require "test_helper"

# A remark is required for every approval, and the remark is shown afterwards (history + printed sign boxes).
class ApprovalRemarkVisibleTest < ActionDispatch::IntegrationTest
  setup do
    @emp = user("1025"); @l1 = @emp.reporting_manager
    @emp.update!(l2_manager: nil)
    @tour = @emp.tours.create!(send_now: true, from_date: Date.current - 5, to_date: Date.current - 4,
      tour_visits_attributes: [ { visit_date: Date.current - 5, place: "Sehore", planned_activity: "Mtg" } ])
  end

  test "tour approval needs a remark, and the remark shows in history and on the print" do
    sign_in @l1
    patch approve_approvals_tour_path(@tour), params: { remark: "  " }
    refute @tour.reload.approved?, "blank remark is refused"
    patch approve_approvals_tour_path(@tour), params: { remark: "Field visit needed – approved" }
    assert @tour.reload.approved?
    get approvals_tour_path(@tour)
    assert_match "Remark: “Field visit needed – approved”", response.body
    assert_match "<div class=\"mt-0.5 text-[9px] italic leading-tight text-slate-600\">“Field visit needed – approved”</div>", response.body
    sign_in @emp
    get tour_path(@tour)
    assert_match "Field visit needed – approved", response.body
  end

  test "claim forward needs a remark; L1 remark and the extra approver box are on the print" do
    @tour.approve!(by: @l1, remark: "ok")
    claim = with_tasks(TourClaim.build_for(@tour))
    claim.claim_incidentals.build(expense_date: @tour.from_date, particular: "Tea", amount: 200)
    claim.save!
    claim.submit!(by: @emp)
    sign_in @l1
    patch forward_approvals_claim_path(claim), params: { remark: "" }
    assert claim.reload.submitted?, "blank remark is refused"
    patch forward_approvals_claim_path(claim), params: { remark: "Bills checked" }
    refute claim.reload.submitted?
    get approvals_claim_path(claim)
    assert_match "“Bills checked”</div>", response.body          # printed sign box of L1
    get tour_path(@tour)                                          # the History link of the claim
    assert_match "Remark: “Bills checked”", response.body
  end
end
