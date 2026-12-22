using JuMP, Ipopt, CSV, DataFrames, Plots

branches = CSV.read("data/branches.csv", DataFrame) 
S_base = 10e6
V_base = 12.66e3
Z_base = V_base^2 / S_base

r_ohm = branches.r_ohm
x_ohm = branches.x_ohm

branches.r_pu = r_ohm ./ Z_base
branches.x_pu = x_ohm ./ Z_base

CSV.write("data/branches.csv", branches)

buses = CSV.read("data/buses.csv", DataFrame)

P_kW = buses.P_kW
Q_kVar = buses.Q_kVAr

buses.P_pu = P_kW .*1e3 ./ S_base
buses.Q_pu = Q_kVar .*1e3 ./ S_base

CSV.write("data/buses.csv", buses)


m = Model(Ipopt.Optimizer)

nb = nrow(buses)
nl = nrow(branches)

 @variable(m,0.8^2<=v[1:nb] <=1.1^2)
 @variable(m,P[1:nl])
 @variable(m,Q[1:nl])
 @variable(m, l[1:nl] >= 0)

 fix(v[1],1.0;force=true)


r = branches.r_pu
x = branches.x_pu
P_load = buses.P_pu
Q_load = buses.Q_pu
from = branches.from_bus
to = branches.to_bus 
for k in 1:nl 
    i = from[k]
    j = to[k]
    children = findall(from .==j)
    @constraint(m, P[k] - r[k]*l[k] == P_load[j] + sum(P[c] for c in children;init=0))
    @constraint(m, Q[k] - x[k]*l[k] == Q_load[j] + sum(Q[c] for c in children;init=0))
    @constraint(m, v[j] == v[i]-2*(r[k]*P[k] + x[k]*Q[k]) + (r[k]^2 + x[k]^2)*l[k])
    @constraint(m, l[k]*v[i] == (P[k]^2 + Q[k]^2))
end
@objective(m, Min, sum(r[k]*l[k] for k in 1:nl))
optimize!(m)

loss_inKw = objective_value(m)*10000
min_val = sqrt(minimum(value.(v)))

println("Minimum voltage: ", min_val)
println("Total loss in kW: ", loss_inKw)
