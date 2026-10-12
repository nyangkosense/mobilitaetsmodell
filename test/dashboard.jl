using Test, Autovergleich
const Dashboard = Autovergleich.Dashboard

@testset "Dashboard: validierte Szenarien und unveränderte Basiskonfiguration" begin
    c = load_config()
    changed = Dashboard.query_config(c, "monthly_rate=400&purchase_price=20000&annual_km=20000&samples=100&risk_weight=0.6&seed=17")
    @test changed["contract"]["lease_total"] == 19200
    @test changed["usage"]["annual_km"] == 20000
    @test changed["simulation"]["samples"] === 100
    @test changed["simulation"]["seed"] === 17
    @test c["contract"]["lease_total"] == 22000
    @test Dashboard.defaults(changed)["monthly_rate"] == 400
    @test changed["contract"]["purchase_price"] == 20000
    @test Dashboard.defaults(changed)["purchase_price"] == 20000
    @test c["contract"]["purchase_price"] == 16000
    for query in ("unknown=1", "samples=1", "samples=100.5", "annual_km=NaN", "risk_weight=2", "seed=-1", "subsidy=0&subsidy=10", "subsidy", "monthly_rate=Inf", "purchase_price=-1", "purchase_price=250001")
        @test_throws ArgumentError Dashboard.query_config(c, query)
    end
    c["contract"]["lease_payments"] = fill(22000/48,48)
    @test !haskey(Dashboard.query_config(c,"monthly_rate=300")["contract"], "lease_payments")
end

@testset "Dashboard: Diagramme stimmen mit Julia-Ergebnissen überein" begin
    c = Dashboard.query_config(load_config(), "samples=100")
    payload = Dashboard.dashboard_payload(c)
    reference = summarize(simulate(c))
    @test payload.summary == reference
    @test payload.months == 48
    @test payload.controls["samples"] == 100
    @test sum(payload.financial.leasing) ≈ 1
    @test sum(payload.financial.used) ≈ 1
    @test sum(payload.total.leasing) ≈ 1
    @test sum(payload.difference.probabilities) ≈ 1
    @test sum(payload.defects.leasing) ≈ 1
    @test sum(payload.defects.used) ≈ 1
    @test payload.defects.leasing[1] == reference["leasing"]["probability_no_defect"]
    @test payload.convergence[end].samples == 100
    equal = Dashboard.distribution_data(fill(5.,10),fill(5.,10))
    @test sum(equal.leasing) ≈ 1
    @test Dashboard.histogram([0.,1.,2.],[0.,1.,2.]) == [1/3,2/3]
    map = Dashboard.robustness_payload(c)
    @test map.samples == 100
    @test length(map.sensitivity) == 4
    current = only(filter(r->r.annual_km == c["usage"]["annual_km"],map.boundaries))
    @test current.monthly_rate ≈ reference["comparison"]["break_even_monthly_rate"]
    @test c["usage"]["annual_km"] == 15000
    changed = Dashboard.dashboard_payload(Dashboard.query_config(c, "purchase_price=20000"))
    @test changed.summary["leasing"] == reference["leasing"]
    @test changed.summary["used"]["components_mean"]["purchase"] == 20000
    # The specification links residual value to purchase price; both cashflows must change.
    @test changed.summary["used"]["components_mean"]["resale"] ≈ reference["used"]["components_mean"]["resale"] * 20000/16000
end

@testset "Dashboard: JSON-Ausgabe" begin
    @test Dashboard.json((a=1,b=true,c=nothing,d=[1,2])) == "{\"a\":1,\"b\":true,\"c\":null,\"d\":[1,2]}"
    @test Dashboard.json("Ä\n\"\\") == "\"Ä\\u000a\\\"\\\\\""
    @test_throws ArgumentError Dashboard.json(NaN)
end

mutable struct MemorySocket <: IO
    input::IOBuffer
    output::IOBuffer
    open::Bool
end
Base.readline(s::MemorySocket; keep=false) = readline(s.input; keep)
Base.isopen(s::MemorySocket) = s.open
Base.close(s::MemorySocket) = (s.open = false)
Base.unsafe_write(s::MemorySocket, p::Ptr{UInt8}, n::UInt) = Base.unsafe_write(s.output, p, n)

@testset "Dashboard: HTTP-Routing ohne Netzwerkport" begin
    config = Dashboard.query_config(load_config(), "samples=100")
    cache = Dict{String,Tuple{String,String}}()
    function request(target; host="127.0.0.1:8080", origin=nothing, method="GET")
        headers = "Host: $host\r\n" * (origin === nothing ? "" : "Origin: $origin\r\n")
        socket = MemorySocket(IOBuffer("$method $target HTTP/1.1\r\n$headers\r\n"),IOBuffer(),true)
        Dashboard.handle(socket, config, 8080, cache)
        String(take!(socket.output))
    end
    @test startswith(request("/"),"HTTP/1.1 200")
    @test occursin("text/javascript",request("/app.js"))
    @test startswith(request("/api/defaults"),"HTTP/1.1 200")
    @test startswith(request("/api/simulate?samples=100"),"HTTP/1.1 200")
    @test length(cache) == 1
    @test startswith(request("/api/simulate?samples=0"),"HTTP/1.1 400")
    @test startswith(request("/api/simulate?unknown=1"),"HTTP/1.1 400")
    @test startswith(request("/api/defaults"; host="example.com"),"HTTP/1.1 403")
    @test startswith(request("/api/defaults"; origin="https://example.com"),"HTTP/1.1 403")
    @test startswith(request("/api/simulate"; method="POST"),"HTTP/1.1 405")
    @test startswith(request("/../Project.toml"),"HTTP/1.1 404")
    @test occursin("annual_km = 20000",request("/api/parameters?annual_km=20000"))
    response = request("/api/defaults")
    header, body = split(response,"\r\n\r\n";limit=2)
    @test parse(Int,match(r"Content-Length: (\d+)",header).captures[1]) == sizeof(body)
    mktempdir() do directory
        path=joinpath(directory,"snapshot.html")
        Dashboard.export_html(path; config, include_robustness=false)
        html=read(path,String)
        @test occursin("window.DASHBOARD_SNAPSHOT=",html)
        @test !occursin("src=\"/app.js\"",html)
        @test !occursin("href=\"/styles.css\"",html)
    end
end
