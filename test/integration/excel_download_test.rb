require "test_helper"
require "roo"

# Every list has "Download Excel": the same rows as the screen (filters / search applied), all pages.
class ExcelDownloadTest < ActionDispatch::IntegrationTest
  setup do
    @admin = user("ADMIN"); @emp = user("1025"); @l1 = @emp.reporting_manager
    @emp.update!(l2_manager: nil)
    @tour = @emp.tours.create!(send_now: true, from_date: Date.current, to_date: Date.current + 1,
      tour_visits_attributes: [ { visit_date: Date.current, place: "Sehore", planned_activity: "Mtg" } ])
  end

  def sheet
    assert_response :success
    assert_equal "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", response.media_type
    assert_match(/attachment; filename=".+_\d\d-\d\d-\d{4}\.xlsx"/, response.headers["Content-Disposition"])
    file = Tempfile.new([ "x", ".xlsx" ]).tap { |f| f.binmode; f.write(response.body); f.close }
    Roo::Excelx.new(file.path).sheet(0)
  end

  test "tour lists download the tours with their status" do
    sign_in @emp
    get tours_path(format: :xlsx)
    s = sheet
    assert_equal "Reference No", s.row(1)[1]
    assert_includes s.column(2), @tour.reference_no
    assert_includes s.column(11), "Sehore"

    sign_in @l1
    get approvals_tours_path(format: :xlsx)
    assert_includes sheet.column(2), @tour.reference_no
    @tour.approve!(by: @l1, remark: "ok")
    get done_approvals_tours_path(format: :xlsx)
    s = sheet
    assert_equal "My Action", s.row(1)[-3]
    assert_includes s.column(s.last_column - 2), "Plan approved"

    get on_tour_today_path(format: :xlsx)
    assert_includes sheet.column(2), @tour.reference_no
  end

  test "All Tours Excel follows the filter, not the page" do
    sign_in @admin
    get masters_all_tours_path(q: @emp.emp_code, format: :xlsx)
    s = sheet
    assert_includes s.column(2), @tour.reference_no
    assert s.column(4).drop(1).all? { |code| code.to_s == @emp.emp_code }, "only the filtered employee"
    get masters_all_tours_path
    assert_match "Download Excel", response.body
    assert_match %r{href="/masters/all_tours\.xlsx"}, response.body
  end

  test "masters, IOM and late claim lists download" do
    Circular.create!(topic_type: "iom", topic: "Office timing change", audience: "all", active: true, created_by: @admin)
    sign_in @admin
    { masters_circulars_path => "Office timing change", masters_travel_modes_path => "Two Wheeler",
      masters_mileage_rates_path => "Two Wheeler", masters_claim_cutoff_rules_path => "All employees",
      masters_finance_codes_path => nil, approvals_late_claim_requests_path => nil }.each do |path, expect|
      get path
      assert_match "Download Excel", response.body, path
      get "#{path}.xlsx"
      s = sheet
      assert s.row(1).compact.any?, path
      assert_includes s.to_a.flatten.map(&:to_s), expect, path if expect
    end
    sign_in @emp
    get circulars_path(format: :xlsx)
    assert_includes sheet.column(2), "Office timing change"
  end
end
