module Dashboard

using ..Autovergleich: load_config, validate_config, simulate, summarize, break_even_rate, convergence
using Sockets, Statistics, TOML

const ASSET_ROOT = joinpath(@__DIR__, "..", "dashboard", "dist")
const FIELDS = Dict(
    "annual_km" => ("usage", "annual_km", 0.0, 60000.0),
    "monthly_rate" => ("contract", "lease_total", 0.0, 2000.0),
    "purchase_price" => ("contract", "purchase_price", 0.0, 250000.0),
    "subsidy" => ("contract", "subsidy", 0.0, 15000.0),
    "risk_weight" => ("simulation", "risk_weight", 0.0, 1.0),
    "organization_hour" => ("preferences", "organization_hour", 0.0, 200.0),
    "downtime_day" => ("preferences", "downtime_day", 0.0, 300.0),
    "unplanned_event" => ("preferences", "unplanned_event", 0.0, 1000.0),
    "samples" => ("simulation", "samples", 100.0, 50000.0),
    "seed" => ("simulation", "seed", 0.0, 2147483647.0))

# Small output-only JSON encoder; input is strictly typed numeric query parameters.
function json(value)
    if value === nothing
        return "null"
    elseif value isa Bool
        return value ? "true" : "false"
    elseif value isa Real
        isfinite(value) || throw(ArgumentError("Nichtendlicher JSON-Wert"))
        return string(value)
    elseif value isa AbstractString || value isa Symbol
        io = IOBuffer()
        print(io, '"')
        for ch in string(value)
            if ch == '"'
                print(io, "\\\"")
            elseif ch == '\\'
                print(io, "\\\\")
            elseif Int(ch) < 0x20
                print(io, "\\u", string(Int(ch); base=16, pad=4))
            else
                print(io, ch)
            end
        end
        print(io, '"')
        return String(take!(io))
    elseif value isa AbstractDict || value isa NamedTuple
        return "{" * join((json(string(k)) * ":" * json(v) for (k,v) in pairs(value)), ',') * "}"
    elseif value isa AbstractVector || value isa Tuple
        return "[" * join(json.(value), ',') * "]"
    end
    throw(ArgumentError("Nicht unterstützter JSON-Typ $(typeof(value))"))
end

function defaults(config)
    result = Dict{String,Any}()
    for (name, (section, key, low, high)) in FIELDS
        value = config[section][key]
        name == "monthly_rate" && (value /= config["simulation"]["months"])
        result[name] = value
    end
    result
end

function query_config(base, query::AbstractString)
    config = deepcopy(base)
    seen = Set{String}()
    for part in split(query, '&'; keepempty=false)
        item = split(part, '='; limit=2)
        length(item) == 2 || throw(ArgumentError("Ungültiger Parameter"))
        name, raw = item
        haskey(FIELDS, name) || throw(ArgumentError("Unbekannter Parameter: $name"))
        name in seen && throw(ArgumentError("Doppelter Parameter: $name"))
        push!(seen, name)
        value = tryparse(Float64, raw)
        section, key, low, high = FIELDS[name]
        value !== nothing && isfinite(value) && low <= value <= high || throw(ArgumentError("$name muss zwischen $low und $high liegen"))
        if name in ("samples", "seed")
            isinteger(value) || throw(ArgumentError("$name muss ganzzahlig sein"))
            config[section][key] = Int(value)
        elseif name == "monthly_rate"
            config[section][key] = value * config["simulation"]["months"]
            pop!(config[section], "lease_payments", nothing)
        else
            config[section][key] = value
        end
    end
    validate_config(config)
end

function histogram(values, edges)
    counts = zeros(Int, length(edges)-1)
    for value in values
        bin = clamp(searchsortedlast(edges, value), 1, length(counts))
        counts[bin] += 1
    end
    counts ./ length(values)
end

function distribution_data(L, G; bins=44)
    lo, hi = min(minimum(L), minimum(G)), max(maximum(L), maximum(G))
    lo == hi && (lo -= 0.5; hi += 0.5)
    edges = collect(range(lo, hi; length=bins+1))
    (edges=edges, leasing=histogram(L, edges), used=histogram(G, edges))
end

function dashboard_payload(config)
    r = simulate(config)
    summary = summarize(r)
    T, rate = config["simulation"]["months"], config["simulation"]["discount_rate"]
    annuity = sum((1+rate)^(-t/12) for t in 1:T)
    delta = r.financial[:,1] - r.financial[:,2]
    lo, hi = min(minimum(delta), 0.0), max(maximum(delta), 0.0)
    if lo == hi
        lo, hi = -1.0, 1.0
    end
    edges = collect(range(lo, hi; length=55))
    max_defects = max(maximum(r.defects), 6)
    # Tail bin means >=6, avoiding many nearly empty bars.
    defect_counts = [[mean(min.(r.defects[:,a], 6) .== k) for k in 0:6] for a in 1:2]
    (summary=summary, controls=defaults(config), months=T, julia_version=string(VERSION),
     annuity=annuity, lease_npv=r.components[1,1,2],
     financial=distribution_data(r.financial[:,1], r.financial[:,2]),
     total=distribution_data(r.financial[:,1]+r.burden[:,1], r.financial[:,2]+r.burden[:,2]),
     difference=(edges=edges, probabilities=histogram(delta, edges)),
     defects=(leasing=defect_counts[1], used=defect_counts[2], maximum=max_defects),
     convergence=convergence(r))
end

function robustness_payload(config)
    config = deepcopy(config)
    # The map deliberately uses a smaller, explicitly labelled sample.
    n = min(config["simulation"]["samples"], 2000)
    config["simulation"]["samples"] = n
    base = summarize(simulate(config))
    current_km = config["usage"]["annual_km"]
    distances = sort(unique([5000., 10000., 15000., 20000., 25000., 30000., 40000., current_km]))
    boundaries = NamedTuple[]
    for km in distances
        changed = deepcopy(config)
        changed["usage"]["annual_km"] = km
        rate = km == current_km ? base["comparison"]["break_even_monthly_rate"] : break_even_rate(simulate(changed))
        push!(boundaries, (annual_km=km, monthly_rate=rate))
    end
    specifications = [
        (label="Benzinpreistrend", section="economy", key="drift", index=1, low=-0.003, high=0.005, unit="Logdrift/Monat"),
        (label="Strompreistrend", section="economy", key="drift", index=2, low=-0.003, high=0.005, unit="Logdrift/Monat"),
        (label="Defektintensität Gebrauchtwagen", section="used", key="base_annual_intensity", index=0, low=0.1, high=0.5, unit="Basis/Jahr"),
        (label="Altersabschreibung", section="residual", key="age_depreciation", index=0, low=0.06, high=0.2, unit="Rate/Jahr")]
    rows = NamedTuple[]
    for spec in specifications
        scores = Float64[]
        for value in (spec.low, spec.high)
            changed = deepcopy(config)
            if spec.index == 0
                changed[spec.section][spec.key] = value
            else
                changed[spec.section][spec.key][spec.index] = value
            end
            push!(scores, summarize(simulate(changed))["comparison"]["objective_difference"])
        end
        push!(rows, (label=spec.label, low=spec.low, high=spec.high, unit=spec.unit,
                     low_score=scores[1], high_score=scores[2]))
    end
    (samples=n, boundaries=boundaries, sensitivity=rows,
     baseline_difference=base["comparison"]["objective_difference"])
end

function respond(socket, status, body; content_type="application/json; charset=utf-8")
    status_text = Dict(200=>"OK", 400=>"Bad Request", 403=>"Forbidden", 404=>"Not Found", 405=>"Method Not Allowed", 500=>"Internal Server Error")[status]
    print(socket, "HTTP/1.1 $status $status_text\r\nContent-Type: $content_type\r\nContent-Length: $(sizeof(body))\r\nConnection: close\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nContent-Security-Policy: default-src 'self'; script-src 'self'; style-src 'self'; connect-src 'self'; img-src 'self' data:; object-src 'none'; frame-ancestors 'none'\r\n\r\n")
    write(socket, body)
end

function handle(socket, base, port, cache)
    try
        request = readline(socket)
        sizeof(request) <= 8192 || throw(ArgumentError("Anfrage zu lang"))
        parts = split(request)
        length(parts) == 3 || throw(ArgumentError("Ungültige HTTP-Anfrage"))
        method, target, _ = parts
        headers = Dict{String,String}()
        header_bytes = 0
        while true
            line = readline(socket)
            isempty(line) && break
            header_bytes += sizeof(line)
            header_bytes <= 16384 || throw(ArgumentError("Header zu lang"))
            kv = split(line, ':'; limit=2)
            length(kv) == 2 || throw(ArgumentError("Ungültiger Header"))
            headers[lowercase(strip(kv[1]))] = strip(kv[2])
        end
        hosts = ("127.0.0.1:$port", "localhost:$port")
        if !(get(headers, "host", "") in hosts) || (haskey(headers, "origin") && !(headers["origin"] in ("http://" .* hosts)))
            respond(socket, 403, json((error="Nur lokaler Zugriff erlaubt",)))
            return
        end
        if method != "GET"
            respond(socket, 405, json((error="Nur GET wird unterstützt",)))
            return
        end
        split_target = split(target, '?'; limit=2)
        path = first(split_target)
        query = length(split_target) == 2 ? split_target[2] : ""
        assets = Dict("/"=>("index.html", "text/html; charset=utf-8"), "/app.js"=>("app.js", "text/javascript; charset=utf-8"), "/styles.css"=>("styles.css", "text/css; charset=utf-8"))
        if haskey(assets, path)
            name, mime = assets[path]
            respond(socket, 200, read(joinpath(ASSET_ROOT, name), String); content_type=mime)
        elseif path == "/api/defaults"
            respond(socket, 200, json((controls=defaults(base), months=base["simulation"]["months"])))
        elseif path in ("/api/simulate", "/api/robustness", "/api/parameters")
            config = query_config(base, query)
            if path == "/api/parameters"
                body = sprint(io -> TOML.print(io, config; sorted=true))
                respond(socket, 200, body; content_type="text/plain; charset=utf-8")
            else
                # One cached response per endpoint, bounded memory; parameters are part of the key.
                key = json(config)
                if !haskey(cache, path) || cache[path][1] != key
                    data = path == "/api/simulate" ? dashboard_payload(config) : robustness_payload(config)
                    cache[path] = (key, json(data))
                end
                respond(socket, 200, cache[path][2])
            end
        else
            respond(socket, 404, json((error="Nicht gefunden",)))
        end
    catch err
        if isopen(socket)
            status = err isa ArgumentError ? 400 : 500
            status == 500 && @error "Dashboard-Anfrage fehlgeschlagen" exception=(err, catch_backtrace())
            try
                respond(socket, status, json((error=status == 400 ? sprint(showerror, err) : "Berechnung fehlgeschlagen. Details im Julia-Terminal.",)))
            catch
            end
        end
    finally
        close(socket)
    end
end

function serve(; config=load_config(), port::Integer=8080)
    1024 <= port <= 65535 || throw(ArgumentError("Port muss zwischen 1024 und 65535 liegen"))
    validate_config(config)
    # Precompile the default calculation before announcing readiness.
    println("Julia bereitet das Dashboard vor …")
    cache = Dict{String,Tuple{String,String}}()
    cache["/api/simulate"] = (json(config), json(dashboard_payload(config)))
    listener = listen(ip"127.0.0.1", port)
    println("Dashboard bereit: http://127.0.0.1:$port\nBeenden mit Strg+C.")
    flush(stdout)
    try
        while isopen(listener)
            socket = accept(listener)
            @async handle(socket, config, port, cache)
        end
    finally
        close(listener)
    end
end

"""Export a self-contained, read-only HTML snapshot with interactive chart tabs."""
function export_html(path; config=load_config(), include_robustness=true)
    data = (simulation=dashboard_payload(config),
            robustness=include_robustness ? robustness_payload(config) : nothing,
            parameters=sprint(io -> TOML.print(io, config; sorted=true)))
    html = read(joinpath(ASSET_ROOT, "index.html"), String)
    css = read(joinpath(ASSET_ROOT, "styles.css"), String)
    js = read(joinpath(ASSET_ROOT, "app.js"), String)
    # Escaping '<' keeps user-provided JSON text from terminating a script element.
    embedded = replace(json(data), "<" => "\\u003c")
    html = replace(html, "<link rel=\"stylesheet\" href=\"/styles.css\">" => "<style>$css</style>")
    html = replace(html, "<script src=\"/app.js\" defer></script>" => "")
    html = replace(html, "href=\"/\"" => "href=\"#\"")
    html = replace(html, "</body>" => "<script>window.DASHBOARD_SNAPSHOT=$embedded;</script><script>$js</script></body>")
    mkpath(dirname(abspath(path)))
    write(path, html)
    abspath(path)
end

end
