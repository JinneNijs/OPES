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


maisy_data = CSV.read("data/maisy_hourly.csv", DataFrame;comment="#")


t_houses = DateTime.(maisy_data.datetime, dateformat"yyyy-mm-dd HH:MM:SS")
maisy_data.local_time = hour.(t_houses) .%24

mean_load_hh1_per_hour = combine(groupby(maisy_data, :local_time), :hh_1000 => mean => :loadhh1)

sort!(mean_load_hh1_per_hour, :local_time)
load1 = mean_load_hh1_per_hour.loadhh1
factor = load1 ./ maximum(load1)

P_load = [buses.P_pu[j] * factor[t] for j in 1:nb, t in 1:24]