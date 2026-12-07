# Admin: every tour of every employee – view, edit, delete.
# Filters: employee, type, stage (pending / plan approved / claim approved / prepared …), tour status,
# a date range on the tour dates, and the sort order HR wants (latest first by default).
class Masters::AllToursController < ApplicationController
  include ExcelDownload
  before_action { raise CanCan::AccessDenied, "Only admin" unless current_user.admin? }

  CLAIM_STATUS = "(SELECT c.status FROM tour_claims c WHERE c.tour_id = tours.id LIMIT 1)".freeze
  TOUR_PENDING  = "tours.status IN ('submitted', 'l1_approved', 'l2_approved')".freeze
  CLAIM_PENDING = "#{CLAIM_STATUS} IN ('submitted', 'l1_approved', 'extra_pending', 'finance_pending', 'finance_query')".freeze
  PREPARED = "(tours.status = 'draft' OR (tours.tour_type = 'local' AND COALESCE(#{CLAIM_STATUS}, 'draft') = 'draft'))".freeze

  # Pending (tour or its claim waiting with someone) first, then everything else, only-saved last.
  PENDING_FIRST = <<~SQL.squish.freeze
    CASE WHEN #{TOUR_PENDING} OR #{CLAIM_PENDING} THEN 0 WHEN #{PREPARED} THEN 2 ELSE 1 END
  SQL

  STAGES = {
    "pending"        => [ "Pending (tour or claim)", "(#{TOUR_PENDING} OR #{CLAIM_PENDING})" ],
    "tour_pending"   => [ "Tour plan pending",       TOUR_PENDING ],
    "claim_pending"  => [ "Claim pending",           CLAIM_PENDING ],
    "plan_approved"  => [ "Plan approved – no claim yet", "tours.tour_type = 'tour' AND tours.status = 'approved' AND #{CLAIM_STATUS} IS NULL" ],
    "claim_approved" => [ "Claim approved",          "#{CLAIM_STATUS} = 'approved'" ],
    "prepared"       => [ "Prepared / saved (not sent)", "(#{PREPARED} OR #{CLAIM_STATUS} = 'draft')" ],
    "returned"       => [ "Returned",                "(tours.status = 'returned' OR #{CLAIM_STATUS} = 'returned')" ],
    "rejected"       => [ "Rejected",                "(tours.status = 'rejected' OR #{CLAIM_STATUS} = 'rejected')" ],
    "cancelled"      => [ "Cancelled",               "tours.status = 'cancelled'" ]
  }.freeze

  # 0 = tour plan running today, 1 = upcoming tour plan, 2 = earlier (and every local mileage month)
  WHEN_SQL = "CASE WHEN tours.tour_type <> 'tour' THEN 2 WHEN tours.from_date <= :today AND tours.to_date >= :today THEN 0 " \
             "WHEN tours.from_date > :today THEN 1 ELSE 2 END".freeze

  SORTS = {
    "current_first" => [ "Today's tours first (then upcoming, then earlier)", nil ],   # built in #order_sql (needs today)
    "newest"        => [ "Latest created first", "tours.created_at DESC, tours.id DESC" ],
    "oldest"        => [ "Oldest created first", "tours.created_at ASC, tours.id ASC" ],
    "tour_date_desc" => [ "Tour date – latest first", "tours.from_date DESC, tours.id DESC" ],
    "tour_date_asc"  => [ "Tour date – oldest first", "tours.from_date ASC, tours.id ASC" ],
    "pending_first" => [ "Pending first", "#{PENDING_FIRST}, tours.created_at DESC" ],
    "employee"      => [ "Employee name A–Z", "users.name ASC, tours.created_at DESC" ]
  }.freeze

  def index
    @sort = SORTS.key?(params[:sort]) ? params[:sort] : "current_first"
    @tours = Tour.includes(:user, :approver, :l2_approver, :tour_claim).joins(:user)
    if params[:q].present?
      q = "%#{Tour.sanitize_sql_like(params[:q].strip)}%"
      @tours = @tours.where("users.name ILIKE :q OR users.emp_code ILIKE :q", q: q)
    end
    @tours = @tours.where(status: params[:status]) if params[:status].present?
    @tours = @tours.where(tour_type: params[:type]) if params[:type].present?
    @tours = @tours.where(STAGES[params[:stage]].last) if STAGES.key?(params[:stage])
    @from = parse_date(params[:from]); @to = parse_date(params[:to])
    @tours = @tours.where("tours.to_date >= ?", @from) if @from       # tour dates overlapping the range
    @tours = @tours.where("tours.from_date <= ?", @to) if @to
    @total = @tours.count
    return send_excel("all_tours", TOUR_HEADERS, tour_rows(@tours.order(Arel.sql(order_sql)).includes(:approver, :l2_approver, :l3_approver, :tour_visits, { approval_steps: :approver }, user: :location, tour_claim: %i[l1_approver l2_approver extra_approver finance_approver returned_by rejected_by]))) if request.format.xlsx?
    # date-wise headings: by created date (latest / oldest created) or by tour date (tour date sorts)
    @group_by = { "current_first" => :current, "newest" => :created, "oldest" => :created,
                  "tour_date_desc" => :tour_date, "tour_date_asc" => :tour_date }[@sort]
    @day_counts = day_counts(@tours) if @group_by
    @tours = @tours.order(Arel.sql(order_sql)).page(params[:page]).per(30)
  end

  # The heading a row is listed under: a day, or for "Today's tours first" [running/upcoming/earlier, start day]
  helper_method def group_day(tour)
    case @group_by
    when :created   then tour.created_at.to_date
    when :tour_date then tour.from_date
    else [ tour_when(tour), tour.from_date ]
    end
  end

  # 0 running today · 1 upcoming · 2 earlier (local mileage is a whole month, so always "earlier")
  helper_method def tour_when(tour)
    today = Date.current
    return 2 unless tour.type_tour?
    tour.from_date <= today && tour.to_date >= today ? 0 : (tour.from_date > today ? 1 : 2)
  end

  private

  def when_sql = Tour.sanitize_sql([ WHEN_SQL, today: Date.current ])

  # running today: latest start first · upcoming: nearest first · earlier: most recent first
  def order_sql
    return SORTS[@sort].last unless @sort == "current_first"
    "#{when_sql}, CASE WHEN #{when_sql} = 1 THEN tours.from_date END ASC, tours.from_date DESC, tours.created_at DESC, tours.id DESC"
  end

  def day_counts(scope)
    scope = scope.unscope(:includes)
    case @group_by
    when :current
      scope.group(Arel.sql(when_sql), "tours.from_date").count.transform_keys { |(w, d)| [ w.to_i, d.to_date ] }
    when :tour_date
      scope.group("tours.from_date").count.transform_keys(&:to_date)
    else
      scope.group(Arel.sql("DATE(tours.created_at AT TIME ZONE 'UTC' AT TIME ZONE '#{Time.zone.tzinfo.name}')")).count.transform_keys(&:to_date)
    end
  end

  def parse_date(value)
    Date.parse(value.to_s) if value.present?
  rescue Date::Error
    nil
  end
end
