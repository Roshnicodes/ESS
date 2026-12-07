# "Download Excel" on a list: the same rows the screen shows (same filters / search), all pages.
module ExcelDownload
  extend ActiveSupport::Concern

  private

  def send_excel(name, headers, rows)
    send_data TableExport.new(sheet: name.to_s.tr("_", " ").titleize, headers: headers, rows: rows).to_xlsx,
              filename: "#{name}_#{Date.current.strftime('%d-%m-%Y')}.xlsx",
              type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
  end

  TOUR_HEADERS = [ "Type", "Reference No", "Employee", "Emp Code", "Designation", "Location", "From Date", "To Date", "Days",
                   "Claim Month", "Places", "Purpose", "Tour Plan Status", "Tour Plan Stage", "Claim Status", "Claim Stage",
                   "Claim Amount", "Balance Amount", "Created On" ].freeze

  # one row per tour (tour plan or local mileage) with its claim
  def tour_rows(tours)
    tours.map do |t|
      c = t.tour_claim
      places = t.tour_visits.map(&:place).compact_blank.uniq.join(", ")
      [ t.type_local? ? "Local Mileage" : "Tour Plan", t.reference_no, t.user&.name, t.user&.emp_code, t.user&.designation,
        t.user&.location&.to_s, t.from_date, t.to_date, t.days, t.claim_month&.strftime("%b-%Y"), places, t.general_description,
        t.status.humanize, t.stage_label, c&.status&.humanize, c&.stage_label, c&.grand_total, c&.balance_amount, t.created_at ]
    end
  end
end
