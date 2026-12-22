using CSV, Statistics, DataFrames, Dates


pv = CSV.read("data/pv.csv", DataFrame;comment="#")
wind = CSV.read("data/wind.csv", DataFrame;comment="#")

t_pv = DateTime.(pv.time, dateformat"yyyy-mm-dd HH:MM:SS")
t_wind = DateTime.(wind.time, dateformat"yyyy-mm-dd HH:MM:SS")

pv.local_time = (hour.(t_pv) .+3) .%24
wind.local_time = (hour.(t_wind) .+3) .%24

mean_pv_electricity_per_hour = combine(groupby(pv, :local_time), :electricity => mean => :pv)
mean_wind_electricity_per_hour = combine(groupby(wind, :local_time), :electricity => mean => :wind)

profiles = innerjoin(mean_pv_electricity_per_hour, mean_wind_electricity_per_hour, on=:local_time)
sort!(profiles, :local_time)
CSV.write("data/profiles.csv", profiles)


nrow(profiles)                                  # should be 24
mean(profiles.pv), mean(profiles.wind)          # the capacity factors
profiles.local_time[argmax(profiles.pv)]        # hour of the PV peak
extrema(profiles.pv), extrema(profiles.wind)    # should lie between 0 and 1