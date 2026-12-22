using JuMP, Ipopt, CSV, DataFrames, Plots, Dates, Statistics

branches = CSV.read("data/branches.csv", DataFrame) 
buses = CSV.read("data/buses.csv", DataFrame)

nb = nrow(buses)
nl = nrow(branches)

S_base = 10e6
V_base = 12.66e3
Z_base = V_base^2 / S_base

r_ohm = branches.r_ohm
x_ohm = branches.x_ohm

branches.r_pu = r_ohm ./ Z_base
branches.x_pu = x_ohm ./ Z_base




P_kW = buses.P_kW
Q_kVar = buses.Q_kVAr

buses.P_pu = P_kW .*1e3 ./ S_base
buses.Q_pu = Q_kVar .*1e3 ./ S_base

S_max = 1e6 / S_base # max power for PV and wind generation in per unit


#### Loading in data for PV and wind generation, as well as household load profiles, and calculating the average electricity generation and load per hour.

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

mean_load_hh1_per_hour = combine(groupby(maisy_data, :local_time), :hh_100038 => mean => :loadhh1)

sort!(mean_load_hh1_per_hour, :local_time)
load1 = mean_load_hh1_per_hour.loadhh1
factor = load1 ./ maximum(load1)

P_load = [buses.P_pu[j] * factor[t] for j in 1:nb, t in 1:24]
Q_load = [buses.Q_pu[j] * factor[t] for j in 1:nb, t in 1:24]




size(P_load)                    # (33, 24)
maximum(factor)                 # 1.0
maximum(sum(P_load, dims=1))    # 0.3715
argmax(factor) - 1              # peak hour


T = 24
### Setting up the optimization model for the base case scenario
m = Model(Ipopt.Optimizer)



 @variable(m,0.95^2<=v[1:nb,1:T] <=1.05^2)
 @variable(m,P[1:nl,1:T])
 @variable(m,Q[1:nl,1:T])
 @variable(m, l[1:nl,1:T] >= 0)
 @variable(m, 0<= S_pv[1:nb]<=S_max)
 @variable(m, 0<= S_wt[1:nb]<=S_max)


@expression(m, P_pv[j in 1:nb, t in 1:T], S_pv[j] * profiles.pv[t])
@expression(m, P_wt[j in 1:nb, t in 1:T], S_wt[j] * profiles.wind[t])

for t in 1:T
    fix(v[1,t],1.0;force=true)
end

r = branches.r_pu
x = branches.x_pu

from = branches.from_bus
to = branches.to_bus 
for t in 1:T
    for k in 1:nl 
        i = from[k]
        j = to[k]
        children = findall(from .==j)
        @constraint(m, P[k,t] + P_pv[j,t] + P_wt[j,t] - r[k]*l[k,t] == P_load[j,t]  + sum(P[c,t] for c in children;init=0))
        @constraint(m, Q[k,t] - x[k]*l[k,t] == Q_load[j,t] + sum(Q[c,t] for c in children;init=0))
        @constraint(m, v[j,t] == v[i,t]-2*(r[k]*P[k ,t] + x[k]*Q[k,t]) + (r[k]^2 + x[k]^2)*l[k,t])
        @constraint(m, l[k,t]*v[i,t] == (P[k,t]^2 + Q[k,t]^2))
        
    end
end

@constraint(m, [j in 1:nb], S_pv[j]+ S_wt[j] <= S_max)
@constraint(m, S_pv[1]==0)
@constraint(m, S_wt[1]==0)

@objective(m, Max, sum(S_pv[j] + S_wt[j] for j in 1:nb))
optimize!(m)


println("DG case non-convex results, max DG:")
tp = argmax(factor)
println("Loss at peak hour: ",sum(r[k]*value(l[k,tp]) for k in 1:nl) * 10," MW")    # Loss in MW
println("Loss per day: ",sum(r[k]*value(l[k,t]) for k in 1:nl, t in 1:T) * 10," MWh")    # Loss in MWh
println("Min voltage:" ,sqrt(minimum(value.(v)))," pu")       
println("Max voltage:", sqrt(maximum(value.(v)))," pu")                    # > 0.95
println("Installed DG: ",objective_value(m)*10,"MW") # DG in MW


println(termination_status(m))
println(sum(value.(S_pv)) * 10, " MW PV, ", sum(value.(S_wt)) * 10, " MW wind")



gap = maximum(value(l[k,t])*value(v[from[k],t]) - value(P[k,t])^2 - value(Q[k,t])^2 for k in 1:nl, t in 1:T)
println("largest SOC gap: ", gap)   