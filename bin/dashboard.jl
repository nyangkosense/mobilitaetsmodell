#!/usr/bin/env julia
using Autovergleich

function main(args)
    if "--help" in args || "-h" in args
        println("Aufruf: julia --project=. bin/dashboard.jl [--port 8080] [--config config/example.toml]")
        return
    end
    options = Dict{String,String}()
    iseven(length(args)) || throw(ArgumentError("Option ohne Wert"))
    for i in 1:2:length(args)
        args[i] in ("--port", "--config") || throw(ArgumentError("Unbekannte Option: $(args[i])"))
        haskey(options, args[i]) && throw(ArgumentError("Doppelte Option: $(args[i])"))
        options[args[i]] = args[i+1]
    end
    config = haskey(options, "--config") ? load_config(options["--config"]) : load_config()
    port = parse(Int, get(options, "--port", "8080"))
    Autovergleich.Dashboard.serve(; config, port)
end

main(ARGS)
