# Stochastischer Autovergleich in Julia

Julia-Anwendung zum stochastischen Vergleich von Elektro-Leasing und
Gebrauchtwagenkauf über standardmäßig 48 Monate. Das Modell berücksichtigt
finanzielle Kosten, technische Zuverlässigkeit, persönliche Belastungen und
Unsicherheit. Die Ergebnisse lassen sich über die Kommandozeile auswerten oder
in einem lokalen Dashboard erkunden.

Die mathematischen Grundlagen und Modellannahmen sind in der
[Modelldokumentation](docs/README.md) beschrieben.

Die mitgelieferte Konfiguration ist **unkalibriert**. Nur Horizont, Leasinggesamtsumme,
Förderbetrag und anfängliche Energiepreise stammen aus der Spezifikation. Alle
anderen Zahlen sind ausdrücklich Beispielannahmen. Die Förderung von 6.000 EUR
ist ein Modellparameter und keine Aussage über ihre tatsächliche Verfügbarkeit.

## Voraussetzungen und Schnellstart

Benötigt wird Julia entsprechend der Kompatibilitätsangabe in
[`Project.toml`](Project.toml), derzeit ab Version 1.10. Der Befehl `julia` muss
über die Umgebungsvariable `PATH` erreichbar sein. Die Anwendung nutzt nur
Julia-Standardbibliotheken; ein zusätzlicher Paketinstallationsschritt ist
nicht erforderlich.

Alle folgenden Befehle werden im Projektverzeichnis ausgeführt. Dateipfade
beziehen sich relativ auf dieses Verzeichnis.

```bash
# Simulation mit der Beispielkonfiguration:
julia --project=. bin/simulate.jl

# Einschließlich Sensitivitätsanalyse:
julia --project=. bin/simulate.jl \
  --sensitivity config/sensitivity.toml --output results

# Größere Stichprobe und expliziter Zufallsstart:
julia --project=. bin/simulate.jl \
  --config config/example.toml --samples 50000 --seed 42 --output results/large

# Interaktives Dashboard:
julia --project=. bin/dashboard.jl
```

`--help` zeigt die Optionen des jeweiligen Programms. Eigene Parameterdateien
werden mit `--config` angegeben. Ergebnisdateien gleichen Namens werden im
gewählten Ausgabeordner überschrieben; für getrennte Rechnungen unterschiedliche
Ordner verwenden.

## Visuelles Dashboard

Das Dashboard kann als lokale Anwendung mit Neuberechnungen oder als
**Offline-Momentaufnahme** genutzt werden. Eine mit `bin/export_dashboard.jl`
erzeugte Datei `results/dashboard.html` lässt sich direkt im Browser öffnen.
Sie enthält alle Diagramme und die Entscheidungslandkarte in einer einzigen
Datei, ohne externe Skripte, Schriftarten oder Netzwerkzugriffe.
Tabs, Diagrammhinweise, der Wechsel zwischen finanziellen und gesamten Kosten
sowie Downloads funktionieren offline. Annahmen sind in der Momentaufnahme
schreibgeschützt.

Für **echte Neuberechnungen mit veränderten Annahmen** den lokalen Julia-Server
im Projektordner starten:

```bash
julia --project=. bin/dashboard.jl
```

Sobald „Dashboard bereit“ erscheint, **http://127.0.0.1:8080** öffnen.
Beenden mit Strg+C. Ein anderer Port oder eine eigene Ausgangskonfiguration sind
möglich:

```bash
julia --project=. bin/dashboard.jl \
  --port 8090 --config config/example.toml
```

Das Dashboard bietet fünf Ansichten:

- **Überblick:** Kostenbestandteile mit negativen Förder-/Verkaufserlösen,
  gepaarte Kostendifferenzen und monetarisierter Belastungsvorteil.
- **Risiko:** Kostenverteilungen, Erwartungswert, Quantil, CVaR und
  Monte-Carlo-Konvergenz. Finanzielle und subjektive Bewertung sind umschaltbar.
- **Alltag & Zuverlässigkeit:** Wahrscheinlichkeit ohne Defekt,
  Ereignishäufigkeiten, Organisationsstunden, Ausfalltage und Wartungstermine.
- **Entscheidungsgrenzen:** Break-even-Kurve, Landkarte aus Fahrleistung und
  Leasingrate sowie Sensitivitäten von Energiepreistrends, Defektintensität und
  Abschreibung.
- **Das Modell:** Abhängigkeiten, Bewertungsformel und Erläuterungen.

Fahrleistung, konstante Leasingrate, Gebrauchtwagen-Kaufpreis, Förderung,
Risikoaversion und persönliche Belastungswerte lassen sich einstellen.
Änderungen werden erst mit **„Szenario berechnen“** übernommen; bis dahin zeigt
ein Hinweis, dass die Ergebnisse noch
zum letzten berechneten Szenario gehören. „Zurücksetzen“ setzt die Eingaben auf
die Ausgangskonfiguration zurück und löst ebenfalls noch keine Berechnung aus.
Der Kaufpreis steht direkt unter der Leasingrate. Er beeinflusst sowohl die
Anfangszahlung als auch den proportional zum Kaufpreis modellierten Restwert.

Die Landkarte wird im Live-Dashboard separat angefordert. Jede Fahrleistung wird
mit Julia neu simuliert; anschließend folgt die Grenzrate aus der bestehenden
Break-even-Berechnung. Zwischen den Stützstellen ist die Grenze linear
interpoliert. Für Landkarte und Sensitivitäten werden höchstens **2.000 Pfade je
Variante** verwendet, sichtbar im Dashboard ausgewiesen. Die Hauptrechnung nutzt
die eingestellte Stichprobe. Eine Grenzlinie ist eine Modellschätzung, keine
präzise Prognose. Der Sensitivitätsvergleich verwendet dieselbe reduzierte
Stichprobe auch für seinen Ausgangswert.

„Ergebnisse“ exportiert Kennzahlen und Diagrammdaten als JSON. Unter „Das Modell“
werden die Parameter des **zuletzt berechneten** Szenarios als TOML exportiert;
diese Datei funktioniert auch mit `bin/simulate.jl`. Einzelne Zukunftspfade
erhält man weiterhin über den CSV-Export des Simulationsprogramms.

Eine neue eigenständige HTML-Momentaufnahme erzeugen:

```bash
julia --project=. bin/export_dashboard.jl \
  --config config/example.toml --output results/dashboard.html
```

Der Server bindet ausschließlich an `127.0.0.1`, nutzt nur Julia-Standardbibliotheken
und stellt keine Dateien außerhalb der festgelegten Dashboard-Dateien bereit.
Es werden keine Konfigurationen im Hintergrund gespeichert oder bestehenden
Simulationsergebnisse überschrieben. Die HTTP-Anbindung ist für den lokalen
Einzelnutzerbetrieb gedacht, nicht als öffentliches Hosting.

Der Quellcode der Oberfläche liegt in `dashboard/dist/`, die Julia-Anbindung in
`src/Dashboard.jl`. Es ist kein JavaScript-Build oder npm-Installationsschritt nötig.

## Ergebnisse

Die Simulation schreibt ihre Ausgaben standardmäßig nach `results/`. Diese
Dateien werden lokal erzeugt und sind nicht Teil des versionierten Quellcodes.

| Datei | Inhalt |
|---|---|
| `report.md` | Lesbarer Vergleich, Kosten, Risiken, Belastung, Zuverlässigkeit und Break-even |
| `summary.toml` | Vollständige Kennzahlen und durchschnittliche Kostenbestandteile |
| `parameters.toml` | Tatsächlich verwendete Parameter inklusive Pfadanzahl und Seed |
| `samples.csv` | Zwei Zeilen je Zukunftspfad, je eine für Leasing und Gebrauchtwagen |
| `convergence.csv` | Erwartungswertdifferenz, Standardfehler, CVaR und J-Differenz für wachsende Teilstichproben |
| `sensitivity.csv` | Optionaler Vergleich der Parameterwerte aus der Szenariodatei |

Die CSV-Dateien enthalten **simulierte Daten**, keine empirischen
Fahrzeugbeobachtungen. Ein Pfad beschreibt einen möglichen Verlauf über den
gesamten Betrachtungszeitraum. `samples.csv` enthält pro Pfad zwei Zeilen:
je eine Zusammenfassung für Leasing und Gebrauchtwagen. Bei 10.000 Pfaden
entstehen somit 20.000 Datenzeilen.

Die CSV-Dateien verwenden Komma als Trenner und Punkt als Dezimalzeichen.
`financial_npv` enthält ausschließlich finanzielle Kosten; `burden_npv` enthält
diskontierte nichtfinanzielle Belastungen. `total_npv` ist deren Summe.
Die zwölf Kostenbestandteile ergeben zusammen exakt `financial_npv`. Kauf und
Kosten sind positiv; Förderung und Verkaufserlös negativ. `residual_nominal`
enthält den undiskontierten Verkaufserlös. Kilometer, Stunden, Tage und
Ereigniszahlen sind physische, undiskontierte Summen.

`comparison.financial_difference` beschreibt **Leasing minus Gebrauchtwagen**.
Ein negatives `objective_difference` spricht nach der gewählten Zielfunktion für
Leasing. `probability_leasing_cheaper` zählt strikt niedrigere finanzielle Kosten;
Gleichstände werden separat ausgewiesen. Die maximale erwartungswertbasierte
finanzielle Prämie für Sorgenfreiheit ist `burden_advantage_leasing` (ΔB).
Bei Risikoaversion entscheidet die vollständige Differenz der Zielfunktionen.

Das Quantil und der CVaR beziehen sich auf das konfigurierte `alpha` (Standard
0,95). CVaR mittelt die teuersten `(1-alpha)` der empirischen Wahrscheinlichkeitsmasse;
an der Grenze wird gegebenenfalls ein Bruchteil einer Beobachtung gewichtet.
Dadurch funktionieren auch kleine Stichproben und Kosten mit Punktmassen korrekt.
Das Quantil verwendet Julias linear interpoliertes Stichprobenquantil. Die
Stichprobenvarianz wird mit dem Nenner `N-1` berechnet.

Die 95%-Intervalle für Erwartungswerte sind Normalapproximationen auf Basis des
Monte-Carlo-Standardfehlers. Sie messen ausschließlich numerische Schätzunsicherheit
bei festen Parametern. Sie sind keine Intervalle für die tatsächlich eintretenden
Kosten und erfassen keine Modell- oder Parameterunsicherheit. `convergence.csv`
vergleicht verschachtelte, also abhängige Teilstichproben. Das Programm stoppt bei
der angeforderten Pfadanzahl; es behauptet keine automatisch nachgewiesene Konvergenz.
Insbesondere CVaR und seltene Großschäden mit mehr Pfaden und weiteren Seeds prüfen.

## Parameter und Modellkonventionen

[`config/example.toml`](config/example.toml) enthält sämtliche Parameter. Werte
werden nicht stillschweigend ergänzt: Fehlende oder unbekannte Schlüssel,
unzulässige Wahrscheinlichkeiten und ungültige Matrizen führen zu Fehlermeldungen.
Eine vollständige Kopie dient als Ausgangspunkt für eigene Szenarien.

| Abschnitt | Inhalt |
|---|---|
| `simulation` | Horizont, Stichprobe, Seed, nominaler Jahreszins, α, Risikoaversion |
| `usage` | Jahresfahrleistung, monatliche Lognormalstreuung, zwölf Saisonfaktoren |
| `economy` | Preise, monatliche Logdrifts/-volatilitäten, gemeinsame Korrelation, Markt und Sprünge |
| `preferences` | Zahlungsbereitschaft je Organisationsstunde, Ausfalltag und ungeplantem Ereignis |
| `contract` | Kaufpreis, Leasingzahlungen, Förderung, Rückgabeschäden und Mehrkilometer |
| `residual` | Alters-/Kilometerabschreibung, Marktbezug und Restwertstreuung |
| `leasing`, `used` | Zustand, Verbrauch, Defekte, Wartung, Garantie und laufende Kosten |
| `leasing.severity`, `used.severity` | Je drei Schadensklassen mit Wahrscheinlichkeit und gemeinsamer Lognormalverteilung |

Die Implementierung trifft folgende explizite Festlegungen, wo die Spezifikation
Vertragsregeln oder zeitliche Details offenlässt:

1. Kauf und optional Förderung in Monat 0 sind undiskontierte Anfangszahlungen.
   Für Monat `t=1:T` wird zunächst die Wirtschaft von `X_(t-1)` nach `X_t`
   fortgeschrieben; alle monatlichen Zahlungen verwenden `X_t` und werden am
   Monatsende diskontiert. Defektintensität und Garantie verwenden Alter und
   Kilometerstand **zu Monatsbeginn**. Verkauf und Rückgabe erfolgen am Ende von T.
2. Fahrleistung und Wirtschaft sind für beide Alternativen identisch. Der
   Wirtschafts-/Mobilitätsprozess und die beiden Fahrzeuge besitzen getrennte
   Zufallsströme. Technische Anfälligkeit bleibt je Fahrzeug und Pfad konstant;
   Defekte sind bedingt unabhängige Poisson-Ziehungen. Garantie ändert ausschließlich
   die vom Nutzer getragenen Reparaturkosten.
3. `economy.correlation` bezieht sich auf die Innovationsreihenfolge Benzin, Strom,
   Inflation, Markt. Auch singuläre positiv semidefinite Matrizen sind erlaubt.
   Die Marktkomponente verwendet ausschließlich Mean-Reversion; der vierte
   Driftwert muss deshalb 0 sein. Anfangsindizes sind 1. Der Sprung ist ein
   gemeinsamer Bernoulli-Schock; seine logarithmische Größe ist je Energieträger fest.
4. Drifts und Volatilitäten sind **monatlich**. `log_mean` und `log_covariance`
   sind Mittelwertvektor und Kovarianzmatrix der **Logarithmen** von Reparatur-EUR,
   Ausfalltagen und Organisationsstunden. Ein marginaler arithmetischer Mittelwert
   ist `exp(log_mean[j] + log_covariance[j][j]/2)`; `exp(log_mean[j])` ist der Median.
   Frailty, Fahrleistung und spezifischer Restwertschock sind auf Erwartungswert 1
   normiert; Energiepreise erhalten gemäß Spezifikation keine solche Korrektur.
5. Wartung wird ausgelöst, sobald die Zeit- **oder** Kilometergrenze erreicht ist.
   Eine Grenze von 0 deaktiviert diesen Auslöser; beide 0 deaktivieren Wartung.
   Es gibt höchstens einen kombinierten Wartungstermin pro Fahrzeug und Monat.
   Danach starten beide Zähler neu. Die Zählerstände seit letzter Wartung sind
   konfigurierbar. Wartung kostet Geld und Zeit, zählt aber nicht als ungeplanter Defekt.
6. Garantie besteht nur unterhalb beider Grenzen (`age < warranty_age_months`
   und `km < warranty_km`); Deckung wird je Schadensklasse festgelegt. Die Grenzen
   sind absolutes Fahrzeugalter und absoluter Kilometerstand, keine Restlaufzeiten.
7. Versicherungsprämie und Steuer werden in zwölf Monatszahlungen aufgeteilt und
   auf Wunsch inflationsindexiert. Wartung, Reparaturen und Ersatzmobilität werden
   immer indexiert. `replacement_per_day` bezeichnet zusätzliche Mobilitätskosten
   **ohne** bereits erfasste Energie. Auch bei Ausfall wird der volle Mobilitätsbedarf
   energetisch berücksichtigt. `replacement_coverage` ist der gedeckte Kostenanteil.
8. Ausfalltage und Organisationsstunden addieren sich einschließlich Wartung.
   Ereignisüberlappungen und über den Horizont hinausreichende Reparaturen werden
   gemäß der Summenspezifikation nicht gekappt. Deshalb sind die Tage keine exakten
   Kalendertage ohne verfügbares Fahrzeug; es wird keine Verfügbarkeitsquote daraus
   berechnet. Ereignisse werden vollständig im Entstehungsmonat bewertet.
9. Die Belastungsformel verwendet monatliche **Zuwächse** von Stunden, Tagen und
   ungeplanten Ereignissen. Kumulierte Zustände werden nicht erneut monetarisiert.
   Persönliche Bewertungssätze bleiben nominal konstant. Mietwagenkosten gehören
   ausschließlich zu den finanziellen Kosten; `downtime_day` bewertet zusätzliche
   nichtfinanzielle Nachteile.
10. Ohne `contract.lease_payments` werden `lease_total/T` pro Monat bezahlt. Mit
    einem Zahlungsvektor muss dessen Länge T und dessen Summe `lease_total` sein.
    Die vorgegebenen 22.000 EUR gelten in der Beispielkonfiguration; eigene
    Vertragsgesamtsummen sind erlaubt. Rückgabeschäden sind nominale Endkosten
    ohne zusätzliche Inflationsindexierung; Mehrkilometer werden ohne Freigrenze
    und ohne Minderkilometererstattung berechnet.

Der Break-even ersetzt den gesamten Leasingzahlungsplan durch eine konstante
Monatsrate. Auf denselben simulierten Pfaden wird `J(L;l)-J(G)=0` durch Bisektion
gelöst. Wegen der Verschiebungsinvarianz von Erwartungswert und CVaR ist die
Funktion hier exakt linear in der Rate. Es wird während der Nullstellensuche
nicht neu simuliert. Eine negative Grenzrate bedeutet, dass keine nichtnegative
Rate Leasing unter diesen Annahmen gleichwertig macht. Ausgewiesene Grenzraten
sind Monte-Carlo-Schätzungen und keine vertraglichen Angebote.

## Sensitivität und weitere Nutzung

[`config/sensitivity.toml`](config/sensitivity.toml) variiert Energiepreistrends,
Defektintensität, Abschreibung, Fahrleistung, Förderung, Belastungsbewertung und
Risikoaversion. Ein Punktpfad wie `economy.drift.1` adressiert das erste
Vektorelement. Jede Variante ändert einen Parameter gegenüber der Ausgangskonfiguration
und verwendet denselben Seed. Bei veränderter Ereigniszahl ändern sich nachfolgende
fahrzeugspezifische Ziehungen; identische Seeds garantieren hier keine vollständige
Zuordnung einzelner Defekte über alle Szenarien. Die gemeinsamen Wirtschafts- und
Fahrleistungsinnovationen bleiben von den Fahrzeugereignissen unabhängig.

Für kombinierte Stressszenarien eine eigene vollständige Parameterdatei verwenden.
Die erste Modellversion nutzt Punktschätzungen und Sensitivitätswerte. Eine
Bayes'sche Parameterverteilung, empirische Kalibrierung, Fahrzeugwechsel,
Finanzierung und dynamische Reparatur-/Verkaufsentscheidungen sind gemäß
Spezifikation spätere Erweiterungen.

Die Bibliothek lässt sich auch direkt aus Julia verwenden:

```julia
using Autovergleich

config = load_config("config/example.toml")
result = simulate(config; n=10_000, seed=42)
summary = summarize(result)
summary["comparison"]
break_even_rate(result)
write_results("results/api", result)
```

## Tests

Die Julia-Tests werden ohne laufenden Dashboard-Server ausgeführt:

```bash
julia --project=. test/runtests.jl
```

Sie prüfen analytisch berechenbare Cashflows, Diskontierung, Garantiegrenzen,
Wartung und Belastungszuwächse, CVaR mit Bruchgewichten, Poisson-Momente,
Reproduzierbarkeit, gemeinsame Umweltpfade, Break-even und Export-Wiedereinlesbarkeit.
Zusätzlich prüfen sie die Konsistenz der Dashboard-Daten, die Eingabevalidierung
und das HTTP-Routing. Die Routingtests verwenden Speicherstreams und benötigen
keinen Netzwerkport.

Für die optionalen Browserprüfungen werden Chromium und Node.js benötigt.
Die folgenden Aufrufe sind für Node.js 20 ausgelegt:

```bash
# Während bin/dashboard.jl läuft, in einem zweiten Terminal:
node --experimental-websocket test/dashboard-browser.mjs

# Nach dem Erzeugen der Offline-Momentaufnahme, ohne HTTP-Server:
node test/dashboard-offline-browser.mjs
```

Die Browserprüfungen decken unter anderem Navigation, Diagramme und die
Darstellung auf unterschiedlichen Bildschirmgrößen ab. Für diese Prüfungen muss
die Ausführungsumgebung den Chromium-Start erlauben; die Live-Prüfung benötigt
zusätzlich lokale Netzwerkports. Ein erfolgreicher Julia-Testlauf ersetzt die
Browserprüfung nicht.
