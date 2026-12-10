module ClaimsHelper
  # Loaded once per page, shared by every row + the "add row" template (178 cities, few modes)
  def claim_cities      = @claim_cities ||= City.active.ordered.to_a
  # A. Travel: exactly the active modes ticked "Claim A (City)" in the Mode of Travel master
  def city_travel_modes
    @city_travel_modes ||= TravelMode.active.where(for_city_travel: true).ordered
                                     .includes(mode_approvers: :user).to_a
  end
  def local_travel_modes = @local_travel_modes ||= TravelMode.local_travel.includes(:mileage_rates).to_a

  # Dropdown list from the master + the mode an older saved row already has (if the master no longer offers it),
  # so opening an old tour / claim never silently changes its mode.
  def modes_with_current(modes, current) = current && !modes.include?(current) ? modes + [ current ] : modes

  def nd(date)  = tag.span(d(date), class: "whitespace-nowrap")
  # date and time may go on two lines on a narrow screen column (never over the next column); one line in print
  def ndt(time) = time && safe_join([ tag.span(d(time), class: "whitespace-nowrap"), tag.span(time.strftime("%I:%M %p"), class: "whitespace-nowrap") ], " ")

  # Read-only column definitions per section, same order/labels as the live ESS claim form:
  # [title, headers (before AMOUNT/DEDUCTION/TOTAL), ->(line) { cells }]
  def claim_sections
    {
      claim_city_travels: [ "A. Travel (City to City)", [ "Date", "Departure City", "Arrived City", "Mode of Travel", "Bill/ Ticket No.", "Remark" ],
        ->(l) { [ nd(l.travel_date), l.departure_city, l.arrival_city, (l.tatkal? ? "#{l.travel_mode} – Tatkal" : l.travel_mode), l.bill_ticket_no, l.remark ] } ],
      claim_local_travels: [ "B. Local Travel", [ "Date", "Place From", "Place To", "Mode of Travel", "Met. Reading from", "Met. Reading to", "KM", "Purpose/Bill or Ticket Ref", "₹/km" ],
        ->(l) { [ nd(l.travel_date), l.place_from, l.place_to, l.travel_mode, l.meter_from || 0, l.meter_to || 0, l.kilometers, l.purpose, l.rate_per_km || "0.00" ] } ],
      claim_lodgings: [ "C. Lodging Expenses (Stay Expenses)", [ "Date", "Place", "From Date", "To Date", "No of Days", "Lodging Rate", "Remark" ],
        ->(l) { [ nd(l.lodging_date), l.place_label, ndt(l.from_date), ndt(l.to_date), l.no_of_days, l.rate, l.remark ] } ],
      claim_daily_allowances: [ "D. Daily Allowance (DA)", [ "Departure City", "From Date", "Arrival City", "To Date", "No of Days", "DA Rate", "Applicable Rate" ],
        ->(l) { [ l.departure_city, ndt(l.departure_at), l.arrival_label, ndt(l.arrival_at), l.no_of_days, l.da_rate, (l.applicable_percent.zero? ? "Not Applicable" : "#{l.applicable_percent}%") ] } ],
      claim_incidentals: [ "E. Incidental Expenses (Misc/Meeting/Others)", [ "Date", "Particular", "Bill No" ],
        ->(l) { [ nd(l.expense_date), l.particular, l.bill_no ] } ]
    }
  end

  # Column kind of a claim table heading, used by the print layout (and screen widths):
  #   c-num  numbers (KM, rate, meter reading, days, amounts) – right aligned, one line, as narrow as the value
  #   c-tight date / mode – one line, as narrow as the value
  #   c-ded / c-ded-remark – the deduction pair, kept small
  #   c-wide  free text (purpose, particular, remark) – gets room for a few words per line
  #   c-mid   place / city – room for a place name
  def claim_col_class(head)
    h = head.to_s
    return "c-ded-remark" if h.match?(/deduction remark/i)
    return "c-ded" if h.match?(/^deduction/i)
    return "c-wide" if h.match?(/purpose|particular|remark|tasks|action points/i)
    return "c-num" if h.match?(/\bkm\b|\/km|reading|rate|days|amt|amount|total/i)
    return "c-tight" if h.match?(/date|mode|bill no|ticket no/i)   # bill / ticket no. (PNR-4455667788) on one line
    return "c-mid" if h.match?(/place|city/i)
    ""
  end
end
