#!/usr/bin/env julia
using Autovergleich, TOML, Printf

function main(args)
    if "--help" in args || "-h" in args
        println("""
        Aufruf: julia --project=. bin/simulate.jl [Optionen]
          --config DATEI       Parameter-TOML (Standard: config/example.toml)
          --samples N          Anzahl Monte-Carlo-Pfade (Standard: 10000)
          --seed N             Reproduzierbarer Zufallsstart
          --output ORDNER      Ergebnisordner (Standard: results)
          --sensitivity DATEI  TOML mit [[scenarios]], parameter und values
          --help               Diese Hilfe
        """)
        return
    end
    allowed = Set(["--config", "--samples", "--seed", "--output", "--sensitivity"])
    options = Dict{String,String}()
    i = 1
    while i <= length(args)
        key = args[i]
        key in allowed || throw(ArgumentError("Unbekannte Option: $key"))
        i < length(args) || throw(ArgumentError("Wert fehlt für $key"))
        haskey(options, key) && throw(ArgumentError("Doppelte Option: $key"))
        options[key] = args[i+1]
        i += 2
    end
    config = haskey(options, "--config") ? load_config(options["--config"]) : load_config()
    n = parse(Int, get(options, "--samples", string(config["simulation"]["samples"])))
    seed = parse(Int, get(options, "--seed", string(config["simulation"]["seed"])))
    output = get(options, "--output", "results")
    println("Simuliere $n gepaarte Pfade …")
    result = simulate(config; n, seed)
    sensitivity_rows = nothing
    if haskey(options, "--sensitivity")
        scenarios = TOML.parsefile(options["--sensitivity"])["scenarios"]
        println("Berechne Sensitivitäten ($(sum(length(s["values"]) for s in scenarios)) Varianten) …")
        sensitivity_rows = sensitivity(config, scenarios; n, seed)
    end
    summary = write_results(output, result; sensitivity_rows)
    cmp = summary["comparison"]
    @printf("Erwartete finanzielle Barwerte: Leasing %.2f EUR, Gebrauchtwagen %.2f EUR\n",
            summary["leasing"]["financial"]["mean"], summary["used"]["financial"]["mean"])
    @printf("Break-even-Leasingrate: %.2f EUR/Monat\n", cmp["break_even_monthly_rate"])
    println("Bevorzugt nach J: $(cmp["preferred"]) (unkalibrierte Modellannahmen)")
    println("Ergebnisse: $(abspath(output))")
end

try
    main(ARGS)
catch err
    if err isa ArgumentError || err isa SystemError || err isa KeyError || err isa TOML.ParserError
        println(stderr, "Fehler: ", sprint(showerror, err))
        exit(1)
    end
    rethrow()
end
