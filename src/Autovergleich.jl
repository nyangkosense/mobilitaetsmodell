module Autovergleich

using Random, Statistics, LinearAlgebra, TOML, Printf

export load_config, validate_config, simulate, summarize, cvar, objective,
       break_even_rate, sensitivity, convergence, write_results, SimulationResult

const COMPONENTS = (:purchase, :lease, :subsidy, :energy, :insurance, :tax,
                    :maintenance, :repair, :replacement, :return_damage,
                    :excess_mileage, :resale)
const DEFAULT_CONFIG = joinpath(@__DIR__, "..", "config", "example.toml")

"""Pathwise discounted costs and undiscounted physical burdens; columns L, G."""
struct SimulationResult
    financial::Matrix{Float64}
    burden::Matrix{Float64}
    organization::Matrix{Float64}
    downtime::Matrix{Float64}
    defects::Matrix{Int}
    maintenance_visits::Matrix{Int}
    components::Array{Float64,3} # path × alternative × component
    distance::Vector{Float64}
    residual::Vector{Float64}   # nominal terminal resale value
    config::Dict{String,Any}
    seed::Int
end

load_config(path::AbstractString=DEFAULT_CONFIG) = validate_config(TOML.parsefile(path))
require(ok, message) = ok || throw(ArgumentError(message))
finite_number(x) = x isa Real && !(x isa Bool) && isfinite(x)
nonnegative(x) = finite_number(x) && x >= 0
probability(x) = finite_number(x) && 0 <= x <= 1
function numeric_vector(x, n, label; nonneg=false)
    require(x isa AbstractVector && length(x) == n, "$label: erwartet $n Einträge")
    require(all(nonneg ? nonnegative : finite_number, x), "$label: ungültige Zahlen")
end

function psd_factor(rows, n, label; correlation=false)
    require(rows isa AbstractVector && length(rows) == n, "$label: falsche Matrixgröße")
    for row in rows
        numeric_vector(row, n, label)
    end
    matrix = reduce(vcat, permutedims.(Float64.(row) for row in rows))
    require(isapprox(matrix, matrix'; atol=1e-12, rtol=0), "$label: Matrix muss symmetrisch sein")
    if correlation
        require(all(x -> isapprox(x, 1; atol=1e-12, rtol=0), diag(matrix)), "$label: Diagonale muss 1 sein")
    end
    eig = eigen(Symmetric(matrix))
    require(minimum(eig.values) >= -1e-12 * max(1, opnorm(matrix)), "$label: Matrix muss positiv semidefinit sein")
    eig.vectors * Diagonal(sqrt.(max.(eig.values, 0.0)))
end

# Reject misspellings and missing values instead of silently substituting assumptions.
function check_schema(actual, template, prefix="")
    require(actual isa AbstractDict, "$prefix: Tabelle erwartet")
    for key in keys(actual)
        require(haskey(template, key) || (prefix == "contract." && key == "lease_payments"),
                "Unbekannter Parameter: $prefix$key")
    end
    for (key, value) in template
        require(haskey(actual, key), "Fehlender Parameter: $prefix$key")
        if value isa AbstractDict
            check_schema(actual[key], value, "$prefix$key.")
        elseif value isa Vector && !isempty(value) && first(value) isa AbstractDict
            require(actual[key] isa Vector && length(actual[key]) == length(value), "$prefix$key: falsche Anzahl")
            for i in eachindex(value)
                check_schema(actual[key][i], value[i], "$prefix$key.$i.")
            end
        end
    end
end

function validate_config(c::AbstractDict)
    check_schema(c, TOML.parsefile(DEFAULT_CONFIG))
    s, u, e, ct = c["simulation"], c["usage"], c["economy"], c["contract"]
    for key in ("months", "samples", "seed")
        require(s[key] isa Integer && !(s[key] isa Bool), "simulation.$key muss ganzzahlig sein")
    end
    require(s["months"] >= 1 && s["samples"] >= 2 && s["seed"] >= 0, "Horizont ≥ 1, Pfade ≥ 2, Seed ≥ 0 erforderlich")
    require(finite_number(s["discount_rate"]) && s["discount_rate"] > -1, "Diskontierungszins muss > -1 sein")
    require(finite_number(s["alpha"]) && 0 < s["alpha"] < 1, "alpha muss in (0,1) liegen")
    require(probability(s["risk_weight"]), "risk_weight muss in [0,1] liegen")
    require(nonnegative(u["annual_km"]) && nonnegative(u["log_sd"]), "Ungültige Fahrleistungsparameter")
    numeric_vector(u["seasonality"], 12, "usage.seasonality"; nonneg=true)
    require(isapprox(mean(u["seasonality"]), 1; atol=1e-10), "Saisonfaktoren müssen Mittelwert 1 haben")
    numeric_vector(e["initial"], 4, "economy.initial")
    require(all(>(0), e["initial"]), "Startpreise/-indizes müssen positiv sein")
    require(e["initial"][3:4] == [1, 1], "Inflations- und Marktindex müssen bei 1 starten")
    numeric_vector(e["drift"], 4, "economy.drift")
    require(e["drift"][4] == 0, "Marktdrift muss 0 sein; stattdessen market_level verwenden")
    numeric_vector(e["log_sd"], 4, "economy.log_sd"; nonneg=true)
    numeric_vector(e["jump_log_size"], 2, "economy.jump_log_size")
    require(probability(e["jump_probability"]), "Ungültige Sprungwahrscheinlichkeit")
    require(nonnegative(e["market_reversion"]) && e["market_reversion"] < 2, "Marktrückkehr muss in [0,2) liegen")
    require(finite_number(e["market_level"]) && e["market_level"] > 0, "Marktniveau muss positiv sein")
    psd_factor(e["correlation"], 4, "economy.correlation"; correlation=true)
    for (key, val) in c["preferences"]
        require(nonnegative(val), "preferences.$key muss nichtnegativ sein")
    end
    for (key, val) in c["residual"]
        require(nonnegative(val), "residual.$key muss nichtnegativ sein")
    end
    for key in ("purchase_price", "lease_total", "subsidy", "included_km", "excess_km_price", "return_log_sd")
        require(nonnegative(ct[key]), "contract.$key muss nichtnegativ sein")
    end
    require(ct["subsidy_month"] isa Integer && !(ct["subsidy_month"] isa Bool) && 0 <= ct["subsidy_month"] <= s["months"], "Fördermonat muss ganzzahlig in 0:T liegen")
    require(probability(ct["return_probability"]) && finite_number(ct["return_log_mean"]), "Ungültige Rückgabeparameter")
    if haskey(ct, "lease_payments")
        numeric_vector(ct["lease_payments"], s["months"], "contract.lease_payments"; nonneg=true)
        require(isapprox(sum(ct["lease_payments"]), ct["lease_total"]; atol=1e-6), "Raten müssen sich zu lease_total summieren")
    end
    for name in ("leasing", "used")
        v = c[name]
        for (key, val) in v
            if key in ("severity", "warranty_coverage")
                continue
            elseif key in ("insurance_indexed", "tax_indexed")
                require(val isa Bool, "$name.$key muss boolesch sein")
            else
                require(nonnegative(val), "$name.$key muss nichtnegativ sein")
            end
        end
        for key in ("maintenance_months", "months_since_maintenance")
            require(v[key] isa Integer && !(v[key] isa Bool), "$name.$key muss ganzzahlig sein")
        end
        require(probability(v["replacement_coverage"]), "Ungültige Ersatzmobilitätsdeckung")
        numeric_vector(v["warranty_coverage"], 3, "$name.warranty_coverage")
        require(all(probability, v["warranty_coverage"]), "Garantiedeckung muss in [0,1] liegen")
        probs = [level["probability"] for level in v["severity"]]
        require(all(probability, probs) && isapprox(sum(probs), 1; atol=1e-12), "$name: Schadenswahrscheinlichkeiten müssen Summe 1 haben")
        for (i, level) in enumerate(v["severity"])
            numeric_vector(level["log_mean"], 3, "$name.severity.$i.log_mean")
            psd_factor(level["log_covariance"], 3, "$name.severity.$i.log_covariance")
        end
    end
    c
end

as_named(x::AbstractDict) = (; (Symbol(k) => as_named(v) for (k, v) in x)...)
as_named(x::AbstractVector) = map(as_named, x)
as_named(x) = x

"""Exact Poisson draw using independent chunks (avoids exp(-λ) underflow)."""
function poisson_draw(rng, rate)
    require(isfinite(rate) && 0 <= rate <= 1e6, "Defektintensität außerhalb numerisch sinnvoller Grenzen [0,10⁶]/Monat")
    count = 0
    remaining = rate
    while remaining > 0
        part = min(remaining, 20.0)
        threshold, product = exp(-part), 1.0
        k = 0
        while product > threshold
            product *= rand(rng)
            k += 1
        end
        count += k - 1
        remaining -= part
    end
    count
end

function simulate(config::AbstractDict; n::Integer=config["simulation"]["samples"], seed::Integer=config["simulation"]["seed"])
    validate_config(config)
    require(n >= 2 && seed >= 0, "Mindestens 2 Pfade und nichtnegativer Seed erforderlich")
    c = as_named(config)
    macro_factor = psd_factor(config["economy"]["correlation"], 4, "economy.correlation"; correlation=true)
    factors = [[psd_factor(level["log_covariance"], 3, "severity") for level in config[name]["severity"]] for name in ("leasing", "used")]
    _simulate(c, deepcopy(Dict{String,Any}(config)), Int(n), Int(seed), macro_factor, factors)
end

function _simulate(c, raw, n, seed, macro_factor, factors)
    # Separate streams keep shared mobility/economy independent of vehicle event counts.
    master = Xoshiro(seed)
    economy_rng, leasing_rng, used_rng = (Xoshiro(rand(master, UInt64)) for _ in 1:3)
    vehicle_rngs = (leasing_rng, used_rng)
    vehicles = (c.leasing, c.used)
    s, e, ct, u, p = c.simulation, c.economy, c.contract, c.usage, c.preferences
    T = s.months
    discounts = [(1 + s.discount_rate)^(-t / 12) for t in 1:T]
    payments = hasproperty(ct, :lease_payments) ? ct.lease_payments : fill(ct.lease_total / T, T)
    financial, burden, hours, days = (zeros(n, 2) for _ in 1:4)
    defects, visits = zeros(Int, n, 2), zeros(Int, n, 2)
    components = zeros(n, 2, length(COMPONENTS))
    distances, residuals = zeros(n), zeros(n)
    macro_noise, event_noise = zeros(4), zeros(3)
    for path in 1:n
        log_prices = log.(e.initial)
        frailty = [exp(v.frailty_log_sd * randn(vehicle_rngs[a]) - v.frailty_log_sd^2 / 2) for (a, v) in enumerate(vehicles)]
        distance = 0.0
        since_month = [v.months_since_maintenance for v in vehicles]
        since_km = [Float64(v.km_since_maintenance) for v in vehicles]
        components[path, 2, 1] = ct.purchase_price
        if ct.subsidy_month == 0
            components[path, 1, 3] = -ct.subsidy
        end
        for t in 1:T
            # Prices X_t for cashflows at t; defect intensity uses start-of-month Z_(t-1).
            mul!(macro_noise, macro_factor, randn(economy_rng, 4))
            jump = rand(economy_rng) < e.jump_probability
            for j in 1:3
                log_prices[j] += e.drift[j] + e.log_sd[j] * macro_noise[j]
            end
            log_prices[4] += e.market_reversion * (log(e.market_level) - log_prices[4]) + e.log_sd[4] * macro_noise[4]
            for j in 1:2
                log_prices[j] += e.jump_log_size[j] * jump
            end
            prices = exp.(log_prices)
            D = u.annual_km / 12 * u.seasonality[mod1(t, 12)] * exp(u.log_sd * randn(economy_rng) - u.log_sd^2 / 2)
            df = discounts[t]
            components[path, 1, 2] += payments[t] * df
            if t == ct.subsidy_month
                components[path, 1, 3] -= ct.subsidy * df
            end
            for a in 1:2
                v, rng = vehicles[a], vehicle_rngs[a]
                age = v.age_months + t - 1
                km = v.odometer_km + distance
                intensity = v.base_annual_intensity == 0 ? 0.0 : v.base_annual_intensity * frailty[a] * exp(v.age_effect * age / 12 + v.mileage_effect * km / 100000) / 12
                count = poisson_draw(rng, intensity)
                monthly_hours, monthly_days = 0.0, 0.0
                repair = 0.0
                for _ in 1:count
                    draw = rand(rng)
                    level = draw < v.severity[1].probability ? 1 : draw < v.severity[1].probability + v.severity[2].probability ? 2 : 3
                    mul!(event_noise, factors[a][level], randn(rng, 3))
                    values = exp.(v.severity[level].log_mean .+ event_noise)
                    coverage = age < v.warranty_age_months && km < v.warranty_km ? v.warranty_coverage[level] : 0.0
                    repair += (1 - coverage) * values[1] * prices[3]
                    monthly_days += values[2]
                    monthly_hours += values[3]
                end
                since_month[a] += 1
                since_km[a] += D
                # Monthly discretization: one combined service if either threshold is reached.
                maintenance = 0.0
                if (v.maintenance_months > 0 && since_month[a] >= v.maintenance_months) || (v.maintenance_km > 0 && since_km[a] >= v.maintenance_km)
                    maintenance = v.maintenance_cost * prices[3]
                    monthly_hours += v.maintenance_hours
                    monthly_days += v.maintenance_days
                    visits[path, a] += 1
                    since_month[a], since_km[a] = 0, 0.0
                end
                components[path, a, 4] += D / 100 * v.consumption_per_100km * prices[a == 1 ? 2 : 1] * df
                components[path, a, 5] += v.insurance_annual / 12 * (v.insurance_indexed ? prices[3] : 1) * df
                components[path, a, 6] += v.tax_annual / 12 * (v.tax_indexed ? prices[3] : 1) * df
                components[path, a, 7] += maintenance * df
                components[path, a, 8] += repair * df
                # Incremental replacement expense, excluding energy already charged above.
                components[path, a, 9] += monthly_days * v.replacement_per_day * (1 - v.replacement_coverage) * prices[3] * df
                burden[path, a] += (p.organization_hour * monthly_hours + p.downtime_day * monthly_days + p.unplanned_event * count) * df
                hours[path, a] += monthly_hours
                days[path, a] += monthly_days
                defects[path, a] += count
            end
            distance += D
        end
        damages = rand(leasing_rng) < ct.return_probability ? exp(ct.return_log_mean + ct.return_log_sd * randn(leasing_rng)) : 0.0
        components[path, 1, 10] = damages * discounts[end]
        components[path, 1, 11] = ct.excess_km_price * max(0, distance - ct.included_km) * discounts[end]
        rv = c.residual
        residuals[path] = ct.purchase_price * exp(-rv.age_depreciation * T / 12 - rv.mileage_depreciation * distance / 100000 + rv.market_elasticity * log_prices[4] + rv.log_sd * randn(used_rng) - rv.log_sd^2 / 2)
        components[path, 2, 12] = -residuals[path] * discounts[end]
        distances[path] = distance
        for a in 1:2
            financial[path, a] = sum(@view components[path, a, :])
        end
    end
    require(all(isfinite, financial) && all(isfinite, burden) && all(isfinite, hours) && all(isfinite, days) && all(isfinite, distances), "Numerischer Überlauf; Parameter prüfen")
    SimulationResult(financial, burden, hours, days, defects, visits, components, distances, residuals, raw, seed)
end

"""Upper-tail empirical CVaR, with fractional mass at the tail boundary (including ties)."""
function cvar(values::AbstractVector, alpha::Real=0.95)
    require(!isempty(values) && all(isfinite, values), "CVaR benötigt endliche, nichtleere Stichprobe")
    require(0 < alpha < 1, "alpha muss in (0,1) liegen")
    ordered = sort(values; rev=true)
    mass = length(values) * (1 - alpha)
    whole = floor(Int, mass)
    fraction = mass - whole
    (sum(@view ordered[1:whole]) + (fraction > 0 ? fraction * ordered[whole + 1] : 0.0)) / mass
end

objective(x; alpha=0.95, risk_weight=0.25) = (1 - risk_weight) * mean(x) + risk_weight * cvar(x, alpha)

function distribution_summary(x, alpha)
    se = std(x) / sqrt(length(x))
    Dict("mean" => mean(x), "variance" => var(x), "std" => std(x),
         "mean_mc_se" => se, "mean_ci95_low" => mean(x) - 1.96se,
         "mean_ci95_high" => mean(x) + 1.96se,
         "quantile" => quantile(x, alpha), "cvar" => cvar(x, alpha))
end

"""Numerically solve the flat monthly leasing rate using CVaR translation equivariance.
For a non-flat configured schedule this replaces the entire schedule with a flat rate.
Returns the algebraic boundary, even when negative (then no nonnegative rate is viable).
"""
function break_even_rate(r::SimulationResult)
    s = r.config["simulation"]
    alpha, weight = s["alpha"], s["risk_weight"]
    annuity = sum((1 + s["discount_rate"])^(-t / 12) for t in 1:s["months"])
    leasing_zero = r.financial[:, 1] + r.burden[:, 1] - r.components[:, 1, 2]
    gap = objective(leasing_zero; alpha, risk_weight=weight) - objective(r.financial[:, 2] + r.burden[:, 2]; alpha, risk_weight=weight)
    # Bisection of the exact affine objective avoids resampling noise during root finding.
    lo, hi = -max(abs(gap) / annuity + 1, 1.0), max(abs(gap) / annuity + 1, 1.0)
    for _ in 1:80
        mid = (lo + hi) / 2
        if gap + annuity * mid > 0
            hi = mid
        else
            lo = mid
        end
    end
    (lo + hi) / 2
end

function summarize(r::SimulationResult)
    s = r.config["simulation"]
    alpha, weight = s["alpha"], s["risk_weight"]
    result = Dict{String,Any}("samples" => size(r.financial, 1), "seed" => r.seed,
                              "alpha" => alpha, "risk_weight" => weight)
    scores = Float64[]
    for (a, name) in enumerate(("leasing", "used"))
        z = r.financial[:, a] + r.burden[:, a]
        score = objective(z; alpha, risk_weight=weight)
        push!(scores, score)
        result[name] = Dict(
            "financial" => distribution_summary(r.financial[:, a], alpha),
            "total" => distribution_summary(z, alpha),
            "burden_mean" => mean(r.burden[:, a]), "objective" => score,
            "financial_objective" => objective(r.financial[:, a]; alpha, risk_weight=weight),
            "defects_mean" => mean(r.defects[:, a]),
            "probability_no_defect" => mean(r.defects[:, a] .== 0),
            "organization_hours_mean" => mean(r.organization[:, a]),
            "downtime_days_mean" => mean(r.downtime[:, a]),
            "downtime_days_quantile" => quantile(r.downtime[:, a], alpha),
            "maintenance_visits_mean" => mean(r.maintenance_visits[:, a]),
            "components_mean" => Dict(string(k) => mean(r.components[:, a, j]) for (j, k) in enumerate(COMPONENTS)))
    end
    delta = r.financial[:, 1] - r.financial[:, 2]
    delta_b = mean(r.burden[:, 2] - r.burden[:, 1])
    p = mean(delta .< 0)
    result["comparison"] = Dict(
        "financial_difference" => distribution_summary(delta, alpha),
        "probability_leasing_cheaper" => p,
        "probability_leasing_cheaper_mc_se" => sqrt(p * (1-p) / length(delta)),
        "probability_financial_tie" => mean(delta .== 0),
        "burden_advantage_leasing" => delta_b,
        "expected_total_difference" => mean(delta) - delta_b,
        "objective_difference" => scores[1] - scores[2],
        "preferred" => scores[1] == scores[2] ? "tie" : scores[1] < scores[2] ? "leasing" : "used",
        "break_even_monthly_rate" => break_even_rate(r))
    result
end

function convergence(r::SimulationResult; sizes=unique(sort([min(size(r.financial, 1), k) for k in (100, 500, 1000, 5000, size(r.financial, 1))])))
    s = r.config["simulation"]
    rows = NamedTuple[]
    for n in sizes
        require(2 <= n <= size(r.financial, 1), "Ungültige Konvergenz-Stichprobengröße")
        L, G = @view(r.financial[1:n, 1]), @view(r.financial[1:n, 2])
        delta = L - G
        jl = objective(L + r.burden[1:n, 1]; alpha=s["alpha"], risk_weight=s["risk_weight"])
        jg = objective(G + r.burden[1:n, 2]; alpha=s["alpha"], risk_weight=s["risk_weight"])
        push!(rows, (samples=n, delta_mean=mean(delta), delta_mc_se=std(delta)/sqrt(n),
                     leasing_cvar=cvar(L, s["alpha"]), used_cvar=cvar(G, s["alpha"]), objective_difference=jl-jg))
    end
    rows
end

function set_parameter!(config, path, value)
    parts = split(path, '.')
    current = config
    for key in parts[1:end-1]
        current = current isa AbstractVector ? current[parse(Int, key)] : current[key]
    end
    key = current isa AbstractVector ? parse(Int, parts[end]) : String(parts[end])
    if current isa AbstractDict
        require(haskey(current, key), "Unbekannter Sensitivitätsparameter $path")
    end
    current[key] = value
    config
end

"""One-at-a-time parameter grid; fixed seed, freshly validated configuration per value."""
function sensitivity(config::AbstractDict, scenarios; n=config["simulation"]["samples"], seed=config["simulation"]["seed"])
    rows = NamedTuple[]
    for scenario in scenarios
        parameter = scenario["parameter"]
        require(!(parameter in ("simulation.months", "simulation.samples", "simulation.seed")), "Horizont, Pfadanzahl und Seed sind keine Sensitivitätsparameter")
        for value in scenario["values"]
            changed = deepcopy(config)
            set_parameter!(changed, parameter, value)
            summary = summarize(simulate(changed; n, seed))
            cmp = summary["comparison"]
            push!(rows, (parameter=parameter, value=value, delta_mean=cmp["financial_difference"]["mean"],
                         objective_difference=cmp["objective_difference"],
                         probability_leasing_cheaper=cmp["probability_leasing_cheaper"],
                         break_even_monthly_rate=cmp["break_even_monthly_rate"], preferred=cmp["preferred"]))
        end
    end
    rows
end

csv_cell(x) = x isa AbstractString ? "\"" * replace(x, "\"" => "\"\"") * "\"" : string(x)
function write_csv(path, header, rows)
    open(path, "w") do io
        println(io, join(csv_cell.(header), ','))
        for row in rows
            println(io, join(csv_cell.(collect(row)), ','))
        end
    end
end

function report(io, summary)
    cmp, L, G = summary["comparison"], summary["leasing"], summary["used"]
    println(io, "# E-Leasing vs. Gebrauchtwagen\n")
    println(io, "Modellrechnung mit unkalibrierten Annahmen; keine bestätigten Angebots- oder Förderdaten.\n")
    println(io, "Pfade: $(summary["samples"]), Seed: $(summary["seed"]), α: $(summary["alpha"]), Risikogewicht: $(summary["risk_weight"]). Alle Kosten sind Barwerte in EUR.\n")
    println(io, "| Kennzahl | Leasing | Gebrauchtwagen |\n|---|---:|---:|")
    for (label, l, g) in (
        ("Erwartete finanzielle Kosten", L["financial"]["mean"], G["financial"]["mean"]),
        ("Standardabweichung finanziell", L["financial"]["std"], G["financial"]["std"]),
        ("Kostenquantil α", L["financial"]["quantile"], G["financial"]["quantile"]),
        ("CVaR α finanziell", L["financial"]["cvar"], G["financial"]["cvar"]),
        ("Monetarisierte Belastung", L["burden_mean"], G["burden_mean"]),
        ("Zielfunktion J", L["objective"], G["objective"]),
        ("Ungeplante Defekte", L["defects_mean"], G["defects_mean"]),
        ("Wahrscheinlichkeit ohne Defekt", L["probability_no_defect"], G["probability_no_defect"]),
        ("Ausfalltage inkl. Wartung", L["downtime_days_mean"], G["downtime_days_mean"]),
        ("Organisationsstunden inkl. Wartung", L["organization_hours_mean"], G["organization_hours_mean"]))
        @printf(io, "| %s | %.3f | %.3f |\n", label, l, g)
    end
    delta = cmp["financial_difference"]
    @printf(io, "\nFinanzieller Aufpreis Leasing: %.2f EUR (95%%-Monte-Carlo-Intervall für den Erwartungswert: [%.2f, %.2f]).\n", delta["mean"], delta["mean_ci95_low"], delta["mean_ci95_high"])
    @printf(io, "\nErwarteter Belastungsvorteil Leasing ΔB: %.2f EUR. Wahrscheinlichkeit finanziell günstiger: %.2f%%.\n", cmp["burden_advantage_leasing"], 100cmp["probability_leasing_cheaper"])
    @printf(io, "\nBreak-even bei konstanter monatlicher Leasingrate: %.2f EUR.\n", cmp["break_even_monthly_rate"])
    if cmp["break_even_monthly_rate"] < 0
        println(io, "Keine nichtnegative Leasingrate erreicht unter diesen Annahmen den Break-even.")
    end
    preferred = Dict("leasing" => "Leasing", "used" => "Gebrauchtwagen", "tie" => "Gleichstand")[cmp["preferred"]]
    println(io, "\nBevorzugte Alternative nach J: **$preferred**.\n")
    println(io, "Die Monte-Carlo-Intervalle beschreiben Simulationsfehler bei festen Parametern, keine Parameter- oder Prognoseunsicherheit. Konvergenz und Sensitivitäten separat prüfen. Ausfalltage sind additive Ereignisdauern ohne Überlappungsbereinigung. Förderung ist eine konfigurierbare Annahme.")
end

function write_results(directory::AbstractString, r::SimulationResult; sensitivity_rows=nothing)
    mkpath(directory)
    summary = summarize(r)
    open(joinpath(directory, "summary.toml"), "w") do io
        TOML.print(io, summary; sorted=true)
    end
    effective = deepcopy(r.config)
    effective["simulation"]["samples"] = size(r.financial, 1)
    effective["simulation"]["seed"] = r.seed
    open(joinpath(directory, "parameters.toml"), "w") do io
        TOML.print(io, effective; sorted=true)
    end
    open(joinpath(directory, "report.md"), "w") do io
        report(io, summary)
    end
    header = vcat(["path", "alternative", "financial_npv", "burden_npv", "total_npv", "organization_hours", "downtime_days", "defects", "maintenance_visits", "distance_km", "residual_nominal"], collect(string.(COMPONENTS)))
    rows = ((i, a == 1 ? "leasing" : "used", r.financial[i,a], r.burden[i,a], r.financial[i,a] + r.burden[i,a],
             r.organization[i,a], r.downtime[i,a], r.defects[i,a], r.maintenance_visits[i,a], r.distance[i],
             a == 1 ? 0.0 : r.residual[i], r.components[i,a,:]...) for i in axes(r.financial,1) for a in 1:2)
    write_csv(joinpath(directory, "samples.csv"), header, rows)
    conv = convergence(r)
    write_csv(joinpath(directory, "convergence.csv"), string.(keys(first(conv))), conv)
    if sensitivity_rows !== nothing && !isempty(sensitivity_rows)
        write_csv(joinpath(directory, "sensitivity.csv"), string.(keys(first(sensitivity_rows))), sensitivity_rows)
    end
    summary
end

include("Dashboard.jl")

end # module
