require "test_helper"

class AllToursFilterTest < ActionDispatch::IntegrationTest
  setup do
    @admin = user("ADMIN"); @emp = user("1025"); @l1 = user("AM001")
    @old = @emp.tours.create!(from_date: Date.new(2026, 8, 3), to_date: Date.new(2026, 8, 4), send_now: true,
      tour_visits_attributes: [ { visit_date: Date.new(2026, 8, 3), place: "Indore", planned_activity: "Old visit" } ])
    @old.update_columns(status: "approved", approved_at: Time.current, decided_by_id: @l1.id, created_at: 2.months.ago)
    @pending = @emp.tours.create!(from_date: Date.current + 3, to_date: Date.current + 4, send_now: true,
      tour_visits_attributes: [ { visit_date: Date.current + 3, place: "Sehore", planned_activity: "New visit" } ])
    @draft = @emp.tours.create!(from_date: Date.current + 10, to_date: Date.current + 11,
      tour_visits_attributes: [ { visit_date: Date.current + 10, place: "Ashta", planned_activity: "Saved only" } ])
    sign_in @admin
  end

  def ids = response.body.scan(%r{href="/tours/(\d+)/edit"}).flatten.map(&:to_i).uniq

  test "by default tours running today come first, then upcoming (nearest first), then earlier" do
    running = @emp.tours.create!(from_date: Date.current - 1, to_date: Date.current + 1, send_now: true,
      tour_visits_attributes: [ { visit_date: Date.current, place: "Bhopal", planned_activity: "Today" } ])
    running.update_columns(created_at: 5.days.ago)   # made long ago, still first
    get masters_all_tours_path
    assert_response :success
    order = ids
    assert order.index(running.id) < order.index(@pending.id), "running today before upcoming"
    assert order.index(@pending.id) < order.index(@draft.id), "nearest upcoming first"
    assert order.index(@draft.id) < order.index(@old.id), "earlier tours last"
    assert_match "On tour today · starts #{running.from_date.strftime('%d/%m/%Y')}", response.body
    assert_match "Upcoming · starts", response.body
    assert_match "Earlier · starts", response.body
  end

  test "rows are grouped under a date heading: today first, older days after" do
    get masters_all_tours_path(sort: "newest")
    today = response.body.index("Today · #{Date.current.strftime('%d/%m/%Y')}")
    old_day = response.body.index(@old.created_at.to_date.strftime("%d/%m/%Y") + "\n")
    assert today, "today's heading"
    assert old_day && today < old_day, "older day comes after today"
    assert_match "(2 created)", response.body   # the two tours made today (pending + draft)
    get masters_all_tours_path(sort: "employee")
    assert_no_match "Today · ", response.body, "no headings when sorted by name"
  end

  test "latest created first, oldest-first and tour-date sorts work" do
    get masters_all_tours_path(sort: "newest")
    assert_response :success
    assert ids.index(@draft.id) < ids.index(@old.id)
    get masters_all_tours_path(sort: "oldest")
    assert ids.index(@old.id) < ids.index(@draft.id)
    get masters_all_tours_path(sort: "tour_date_desc")
    assert ids.index(@draft.id) < ids.index(@pending.id)
    get masters_all_tours_path(sort: "pending_first")
    assert_equal @pending.id, (ids & [ @old.id, @pending.id, @draft.id ]).first
  end

  test "stage and date filters" do
    get masters_all_tours_path(stage: "pending")
    assert_includes ids, @pending.id
    assert_not_includes ids, @old.id
    assert_not_includes ids, @draft.id

    get masters_all_tours_path(stage: "prepared")
    assert_includes ids, @draft.id
    assert_not_includes ids, @pending.id

    get masters_all_tours_path(from: "2026-08-01", to: "2026-08-31")
    assert_equal [ @old.id ], ids & [ @old.id, @pending.id, @draft.id ]
  end
end
