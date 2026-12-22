# Reads the hourly household loads from the MAISY sample file (second sheet, "END USE")
# and writes them to a clean CSV: one row per hour, one column per household, values in kW.
# Needs one extra package, add it once with:  ] add XLSX

using XLSX, CSV, DataFrames, Dates

const INFILE  = "data/MAISY_RECS_SAMPLE.xlsx"   # raw file, only read, never changed
const OUTFILE = "data/maisy_hourly.csv"
const END_USE = "DU TOTAL"   # total of the dwelling. Other options: SH, AC, WH, REFFRZ, APPL, LITTV, OTHR
const YEAR    = 2018         # ASSUMPTION: the file gives no year (see step 3)

# 1. Read the second sheet as one big matrix. Row 1 holds the column names.
raw    = XLSX.readxlsx(INFILE)["END USE"][:]
header = strip.(string.(raw[1, :]))

# 2. Find the columns and rows we need.
#    Hour columns are called e.g. "m1-d1-hr1"; the first 99 columns describe the household.
label     = r"^m(\d+)-d(\d+)-hr(\d+)$"
hour_cols = findall(name -> occursin(label, name), header)
id_col    = findfirst(==("recsid"), header)
use_col   = findfirst(==("end use"), header)
rows      = [r for r in 2:size(raw, 1) if !ismissing(raw[r, use_col]) && strip(raw[r, use_col]) == END_USE]

# 3. Turn each label into a timestamp. MAISY counts hours 1-24, DateTime counts 0-23,
#    so hr1 becomes 00:00 (the hour from 00:00 to 01:00).
function to_datetime(name)
    m, d, h = parse.(Int, match(label, name).captures)
    return DateTime(YEAR, m, d, h - 1)
end

# 4. Build the table: every household row becomes a column.
loads = DataFrame(datetime = to_datetime.(header[hour_cols]))
for r in rows
    loads[!, "hh_$(raw[r, id_col])"] = Float64.(raw[r, hour_cols])
end

# 5. Check before writing: a full year, without gaps or double hours.
@assert !isempty(rows) "no rows found for end use $END_USE"
@assert nrow(loads) == 8760
@assert all(diff(loads.datetime) .== Hour(1))

# 6. Write the CSV, with timestamps like 2018-01-01 00:00:00.
CSV.write(OUTFILE, loads; dateformat = "yyyy-mm-dd HH:MM:SS")

println("Wrote $(nrow(loads)) hours for $(length(rows)) households to $OUTFILE")
