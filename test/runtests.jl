using Test, Autovergleich, Random, Statistics, TOML

include("dashboard.jl")

function deterministic_config(; months=48)
    c = load_config()
    c["simulation"]["months"] = months
    c["simulation"]["discount_rate"] = 0.0
    c["contract"]["subsidy_month"] = min(3, months)
    c["usage"]["log_sd"] = 0.0
    c["economy"]["drift"] .= 0.0
    c["economy"]["log_sd"] .= 0.0
    c["economy"]["jump_probability"] = 0.0
    c["contract"]["return_probability"] = 0.0
    c["residual"]["log_sd"] = 0.0
    for name in ("leasing", "used")
        v = c[name]
        v["base_annual_intensity"] = 0.0
        v["maintenance_months"] = 0
        v["maintenance_km"] = 0.0
    end
    c
end

@testset "Analytische finanzielle Referenz" begin
    c = deterministic_config()
    r = simulate(c; n=4)
    distance = 60000.0
    residual = 16000 * exp(-0.12 * 4 - 0.35 * distance/100000)
    leasing = 22000 - 6000 + distance/100 * 18 * 0.30 + 900*4
    used = 16000 - residual + distance/100 * 6.5 * 2.50 + (650+150)*4
    @test all(isapprox.(r.financial[:,1], leasing))
    @test all(isapprox.(r.financial[:,2], used))
    @test all(r.burden .== 0)
    @test all(r.distance .== distance)
    @test all(isapprox.(r.residual, residual))
    @test dropdims(sum(r.components; dims=3); dims=3) ≈ r.financial
    @test summarize(r)["leasing"]["probability_no_defect"] == 1
    @test break_even_rate(r) ≈ (used - (leasing - 22000))/48
end

@testset "Diskontierung, Zahlungsplan, Förderung und Rückgabe" begin
    c = deterministic_config(; months=12)
    c["simulation"]["discount_rate"] = 0.12
    c["contract"]["subsidy_month"] = 0
    c["contract"]["lease_payments"] = [1000.0 for _ in 1:12]
    c["contract"]["lease_total"] = 12000.0
    c["contract"]["included_km"] = 10000.0
    c["contract"]["return_probability"] = 1.0
    c["contract"]["return_log_mean"] = log(500.0)
    c["contract"]["return_log_sd"] = 0.0
    r = simulate(c; n=2)
    @test r.components[1,1,2] ≈ sum(1000/1.12^(t/12) for t in 1:12)
    @test r.components[1,1,3] == -6000
    @test r.components[1,1,10] ≈ 500/1.12
    @test r.components[1,1,11] ≈ 5000*0.12/1.12
    @test r.components[1,2,12] ≈ -r.residual[1]/1.12
    c["contract"]["subsidy_month"] = 12
    @test simulate(c; n=2).components[1,1,3] ≈ -6000/1.12
end

@testset "CVaR: diskrete Grenzen, Bindungen und Verschiebung" begin
    @test cvar([1.,2.,3.,4.], 0.5) ≈ 3.5
    @test cvar([1.,2.,3.,4.], 0.625) ≈ (4 + 0.5*3)/1.5
    @test cvar([1.,2.,3.,4.], 0.99) ≈ 4
    @test cvar(fill(7., 17), 0.95) ≈ 7
    @test cvar([1.,2.,3.,4.] .+ 50, 0.625) ≈ cvar([1.,2.,3.,4.], 0.625)+50
    @test objective([1.,2.,3.,4.]; risk_weight=0) ≈ 2.5
    @test objective([1.,2.,3.,4.]; risk_weight=1, alpha=0.5) ≈ 3.5
    @test_throws ArgumentError cvar(Float64[])
    @test_throws ArgumentError cvar([1.], 1)
end

@testset "Preisprozesse, gemeinsamer Sprung, Inflation und Markt" begin
    c = deterministic_config(; months=2)
    c["economy"]["drift"] = [0.01, 0.02, log(1.1), 0.0]
    c["economy"]["jump_probability"] = 1.0
    c["economy"]["jump_log_size"] = [0.1, 0.2]
    c["economy"]["market_level"] = 2.0
    c["economy"]["market_reversion"] = 0.5
    c["leasing"]["maintenance_months"] = 1
    r = simulate(c; n=2)
    @test r.components[1,1,4] ≈ sum(1250/100*18*0.30*exp(0.22*t) for t in 1:2)
    @test r.components[1,2,4] ≈ sum(1250/100*6.5*2.50*exp(0.11*t) for t in 1:2)
    @test r.components[1,1,5] ≈ 900/12*(1.1+1.1^2)
    @test r.components[1,2,6] ≈ 150/12*2
    @test r.components[1,1,7] ≈ 300*(1.1+1.1^2)
    @test r.residual[1] ≈ 16000*exp(-0.12*2/12-0.35*2500/100000)*2^0.75
    @test r.burden[1,1] ≈ 2*(25*1.5+20*0.25)
end

@testset "Korrelierte Normalinnovationen" begin
    corr = [[1.0, 0.6, -0.2], [0.6, 1.0, 0.1], [-0.2, 0.1, 1.0]]
    factor = Autovergleich.psd_factor(corr, 3, "test"; correlation=true)
    expected = reduce(vcat, permutedims.(corr))
    @test factor * factor' ≈ expected
    sample = factor * randn(Xoshiro(10), 3, 30000)
    @test maximum(abs.(cov(sample; dims=2) - expected)) < 0.035
end

@testset "Wartung, inkrementelle Belastung und Ersatzmobilität" begin
    c = deterministic_config(; months=12)
    for name in ("leasing", "used")
        c[name]["maintenance_months"] = 6
        c[name]["maintenance_km"] = 7500.0
    end
    r = simulate(c; n=2)
    @test all(r.maintenance_visits .== 2) # Zeit- und km-Grenze: ein Termin
    @test all(r.defects .== 0)
    @test r.components[1,1,7] == 600
    @test r.organization[1,1] == 3
    @test r.downtime[1,1] == 0.5
    @test r.burden[1,1] == 25*3 + 20*0.5
    @test r.components[1,1,9] == 0.5*45*0.5
    @test r.components[1,1,4] ≈ 15000/100*18*0.30
    c["leasing"]["maintenance_months"] = 0
    c["leasing"]["maintenance_km"] = 5000.0
    @test simulate(c; n=2).maintenance_visits[1,1] == 3
end

@testset "Garantie deckt Kosten, nicht Defekte oder Zeit" begin
    c = deterministic_config(; months=1)
    v = c["leasing"]
    v["base_annual_intensity"] = 36.0
    v["frailty_log_sd"] = 0.0
    v["age_effect"] = 0.0
    v["mileage_effect"] = 0.0
    v["warranty_coverage"] = [1.0, 1.0, 1.0]
    for severity in v["severity"]
        severity["log_mean"] = log.([100., 2., 3.])
        severity["log_covariance"] = [zeros(3) for _ in 1:3]
    end
    covered = simulate(c; n=200)
    v["warranty_coverage"] .= 0.0
    uncovered = simulate(c; n=200)
    @test covered.defects == uncovered.defects
    @test sum(covered.defects[:,1]) > 0
    @test all(covered.components[:,1,8] .== 0)
    @test uncovered.components[:,1,8] ≈ 100 .* uncovered.defects[:,1]
    @test covered.downtime[:,1] ≈ 2 .* covered.defects[:,1]
    @test covered.burden == uncovered.burden
    v["warranty_coverage"] .= 1.0
    v["warranty_age_months"] = 0.0
    @test simulate(c; n=200).components[:,:,8] == uncovered.components[:,:,8]
    v["warranty_age_months"] = 48.0
    v["warranty_km"] = 0.0
    @test simulate(c; n=200).components[:,:,8] == uncovered.components[:,:,8]
end

@testset "Zufallsverteilungen und Reproduzierbarkeit" begin
    rng = Xoshiro(42)
    draws = [Autovergleich.poisson_draw(rng, 2.5) for _ in 1:40000]
    @test abs(mean(draws)-2.5) < 0.04
    @test abs(var(draws)-2.5) < 0.10
    @test Autovergleich.poisson_draw(rng, 0) == 0
    high = [Autovergleich.poisson_draw(rng, 50.0) for _ in 1:10000]
    @test abs(mean(high)-50) < 0.3
    c = load_config()
    first, second = simulate(c; n=200), simulate(c; n=200)
    @test first.financial == second.financial
    @test first.burden == second.burden
    @test first.financial != simulate(c; n=200, seed=77).financial
    c["used"]["base_annual_intensity"] *= 2
    changed = simulate(c; n=200)
    @test changed.distance == first.distance
    @test changed.financial[:,1] == first.financial[:,1]
    @test convergence(first)[end].delta_mean ≈ mean(first.financial[:,1]-first.financial[:,2])
end

@testset "Numerischer Break-even auch bei ungleichmäßigen Raten" begin
    c = load_config()
    c["contract"]["lease_payments"] = [fill(200.0,24); fill((22000-24*200)/24,24)]
    r = simulate(c; n=500)
    rate = break_even_rate(r)
    s = c["simulation"]
    annuity = sum((1+s["discount_rate"])^(-t/12) for t in 1:48)
    zL = r.financial[:,1] + r.burden[:,1] - r.components[:,1,2] .+ rate*annuity
    zG = r.financial[:,2] + r.burden[:,2]
    @test objective(zL; alpha=s["alpha"], risk_weight=s["risk_weight"]) ≈ objective(zG; alpha=s["alpha"], risk_weight=s["risk_weight"])
end

@testset "Validierung und singuläre PSD-Matrizen" begin
    c = load_config()
    for (table, key, value) in (("simulation", "alpha", 1.0), ("economy", "market_level", 0.0),
                               ("used", "base_annual_intensity", -1.0), ("simulation", "months", 1.5),
                               ("contract", "subsidy_month", 49), ("leasing", "warranty_coverage", [2.,0.,0.]))
        bad = deepcopy(c)
        bad[table][key] = value
        @test_throws ArgumentError validate_config(bad)
    end
    bad = deepcopy(c)
    bad["economy"]["correlation"][1][2] = 0.9
    @test_throws ArgumentError validate_config(bad)
    bad["economy"]["correlation"][2][1] = 0.9
    bad["economy"]["correlation"][1][3] = 0.9
    bad["economy"]["correlation"][3][1] = 0.9
    @test_throws ArgumentError validate_config(bad)
    c["economy"]["correlation"] = [ones(4) for _ in 1:4]
    @test all(isfinite, simulate(c; n=2).financial)
    c["usage"]["annual_kmm"] = 1000
    @test_throws ArgumentError validate_config(c)
end

@testset "Sensitivitäten und Exporte" begin
    c = deterministic_config()
    rows = sensitivity(c, [Dict("parameter"=>"contract.subsidy", "values"=>[0.,6000.])]; n=4)
    @test rows[1].delta_mean - rows[2].delta_mean ≈ 6000
    @test c["contract"]["subsidy"] == 6000
    r = simulate(c; n=4, seed=5)
    mktempdir() do dir
        write_results(dir, r; sensitivity_rows=rows)
        @test all(isfile(joinpath(dir, file)) for file in ("summary.toml", "parameters.toml", "report.md", "samples.csv", "convergence.csv", "sensitivity.csv"))
        @test TOML.parsefile(joinpath(dir,"summary.toml"))["samples"] == 4
        saved = load_config(joinpath(dir, "parameters.toml"))
        @test simulate(saved).financial == r.financial
        lines = readlines(joinpath(dir,"samples.csv"))
        @test length(lines) == 9
        @test all(length(split(line, ',')) == length(split(first(lines), ',')) for line in lines)
    end
end
