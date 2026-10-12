#!/usr/bin/env julia
using Autovergleich

function main(args)
    if "--help" in args || "-h" in args
        println("Aufruf: julia --project=. bin/export_dashboard.jl [--config DATEI] [--output results/dashboard.html]")
        return
    end
    iseven(length(args)) || throw(ArgumentError("Option ohne Wert"))
    options = Dict{String,String}()
    for i in 1:2:length(args)
        args[i] in ("--config", "--output") || throw(ArgumentError("Unbekannte Option $(args[i])"))
        haskey(options,args[i]) && throw(ArgumentError("Doppelte Option $(args[i])"))
        options[args[i]]=args[i+1]
    end
    config=haskey(options,"--config") ? load_config(options["--config"]) : load_config()
    path=get(options,"--output","results/dashboard.html")
    println("Berechne Diagramme und Entscheidungslandkarte …")
    output=Autovergleich.Dashboard.export_html(path; config)
    println("Offline-Dashboard: $output")
end
main(ARGS)
