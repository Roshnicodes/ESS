require "caxlsx"

# Any list in ESS as an Excel sheet: a green bold header row (frozen), then one row per record.
# Dates / times are written as dd/mm/yyyy text (as on screen), numbers stay numbers.
class TableExport
  def initialize(sheet:, headers:, rows:)
    @sheet, @headers, @rows = sheet.to_s.first(31), headers, rows
  end

  def to_xlsx
    pkg = Axlsx::Package.new
    pkg.workbook.add_worksheet(name: @sheet.presence || "Sheet1") do |ws|
      head  = ws.styles.add_style(b: true, bg_color: "1F8445", fg_color: "FFFFFF", alignment: { vertical: :center, wrap_text: true })
      money = ws.styles.add_style(format_code: "#,##0.00")
      ws.add_row @headers, style: head
      @rows.each do |row|
        values = row.map { |v| cell(v) }
        ws.add_row values, types: values.map { |v| v.is_a?(Numeric) ? :float : :string },
                           style: values.map { |v| v.is_a?(Float) ? money : nil }
      end
      ws.column_widths(*@headers.each_with_index.map { |h, i| width(h, i) })
      ws.sheet_view.pane { |p| p.top_left_cell = "A2"; p.state = :frozen; p.y_split = 1 }
    end
    pkg.to_stream.read
  end

  private

  def cell(v)
    case v
    when nil then ""
    when ActiveSupport::TimeWithZone, Time, DateTime then v.in_time_zone.strftime("%d/%m/%Y %I:%M %p")
    when Date then v.strftime("%d/%m/%Y")
    when BigDecimal then v.to_f
    when Integer, Float then v
    when true then "Yes"
    when false then "No"
    else v.to_s
    end
  end

  def width(header, i)
    longest = @rows.first(300).map { |r| cell(r[i]).to_s.length }.max.to_i
    [ [ header.to_s.length, longest ].max + 2, 60 ].min.clamp(8, 60)
  end
end
