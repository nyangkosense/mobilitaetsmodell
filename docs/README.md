# Ein stochastisches Entscheidungsmodell zum Vergleich von Elektrofahrzeug-Leasing und Gebrauchtwagenkauf

**Methodische Beschreibung, Annahmen und Grenzen des Modells**  
*Version 0.1 – Konzeptionelles Modell*

## Abstract

Dieses Projekt entwickelt ein stochastisches Entscheidungsmodell zur ökonomischen Bewertung zweier Mobilitätsalternativen: dem Leasing eines neuen Elektrofahrzeugs und dem Kauf eines gebrauchten Verbrenners. Der Betrachtungszeitraum beträgt 48 Monate.

Im Unterschied zu klassischen Total-Cost-of-Ownership-Modellen (TCO) berücksichtigt der Ansatz neben direkten finanziellen Kosten auch unsichere zukünftige Energiepreise, Reparaturereignisse, Fahrzeugausfälle, Restwertentwicklungen und nichtfinanzielle Belastungen.

Ein besonderer Schwerpunkt liegt auf der Quantifizierung von *Sorgenfreiheit*: dem individuellen ökonomischen Wert geringer organisatorischer Belastung, hoher Zuverlässigkeit und planbarer Kosten.

Die Modellierung erfolgt mittels zeitdiskreter stochastischer Prozesse und Monte-Carlo-Simulation. Die Entscheidung wird anhand erwarteter Gesamtkosten sowie risikoadjustierter Kostenmaße getroffen.

Das Modell ist als Entscheidungsunterstützung konzipiert. Es erhebt ausdrücklich keinen Anspruch auf eine exakte Vorhersage individueller Fahrzeugkosten oder zukünftiger Marktbedingungen.

## 1. Problemstellung und Motivation

Die Entscheidung zwischen Leasing und Gebrauchtwagenkauf wird häufig anhand von Anschaffungskosten, monatlichen Raten und geschätzten Betriebskosten getroffen. Diese Betrachtung ist jedoch unvollständig.

Insbesondere bei einem angespannten Gebrauchtwagenmarkt können relativ hohe Anschaffungspreise mit zunehmenden technischen Risiken und einem unsicheren Wiederverkaufswert zusammentreffen. Demgegenüber bietet das Leasing eines Neufahrzeugs eine vergleichsweise gut planbare vertragliche Kostenstruktur, allerdings ohne Eigentumserwerb und mit spezifischen Rückgabe- und Vertragsrisiken.

Hinzu kommen unterschiedliche Energiekosten zwischen Elektrofahrzeugen und Verbrennern sowie die Unsicherheit zukünftiger Energiepreisentwicklungen.

Ein weiterer, häufig vernachlässigter Aspekt ist der persönliche Aufwand des Fahrzeugbesitzes. Werkstattbesuche, unerwartete Reparaturen, Mobilitätsausfälle und organisatorische Tätigkeiten verursachen Belastungen, die über die unmittelbaren Rechnungsbeträge hinausgehen.

Die zentrale Forschungsfrage lautet daher:

> Welche Mobilitätsalternative minimiert über vier Jahre die erwarteten, risikoadjustierten Gesamtkosten unter Berücksichtigung finanzieller und nichtfinanzieller Belastungen?

## 2. Methodischer Ansatz

Das Problem wird als zeitdiskretes stochastisches Entscheidungsmodell mit einem Horizont von 48 Monaten formuliert.

Betrachtet werden zwei Alternativen:

- **L:** Leasing eines neuen Elektrofahrzeugs.
- **G:** Kauf eines gebrauchten Verbrenners.

Für beide Alternativen werden monatliche Zahlungsströme, Fahrzeugzustände und zufällige Ereignisse simuliert.

Die wesentlichen Unsicherheiten betreffen die Entwicklung von Strom- und Kraftstoffpreisen, den zukünftigen Restwert des Gebrauchtwagens sowie Häufigkeit, Schwere und Folgen technischer Defekte.

Die wirtschaftliche Umwelt wird durch korrelierte stochastische Preisprozesse beschrieben. Technische Defekte werden über alters- und laufleistungsabhängige Ereignisintensitäten modelliert. Reparaturkosten, Ausfallzeiten und organisatorischer Aufwand werden als voneinander abhängige Zufallsgrößen behandelt.

Durch Monte-Carlo-Simulation entstehen Wahrscheinlichkeitsverteilungen möglicher Gesamtkosten statt einzelner deterministischer Kostenschätzungen.

Die beiden Alternativen werden innerhalb eines Simulationsdurchlaufs unter identischen makroökonomischen Bedingungen und demselben Mobilitätsbedarf bewertet.

## 3. Kosten- und Entscheidungsmodell

Die finanziellen Gesamtkosten einer Alternative $a$ ergeben sich aus dem diskontierten Zahlungsstrom:

$$
C^a=\sum_{t=0}^{48}\frac{CF_t^a}{(1+r)^{t/12}}
$$

Dabei bezeichnet $CF_t^a$ den Netto-Cashflow des Monats $t$ und $r$ den effektiven jährlichen nominalen Diskontierungszins.

Die Zahlungsströme umfassen insbesondere Leasingraten beziehungsweise Kaufpreis, Förderung, Energie, Versicherung, Steuern, Wartung, Reparaturen, Ersatzmobilität und gegebenenfalls Rückgabekosten. Beim Gebrauchtwagen wird der Verkaufserlös nach vier Jahren gegengerechnet.

Die nichtfinanzielle Belastung wird separat über Zeitaufwand, Fahrzeugausfälle und ungeplante Ereignisse monetarisiert:

$$
B^a=\sum_{t=1}^{48}
\frac{v_O O_t^a+v_U U_t^a+v_N N_t^a}
{(1+r)^{t/12}}
$$

Die Parameter $v_O$, $v_U$ und $v_N$ repräsentieren individuelle Zahlungsbereitschaften zur Vermeidung der jeweiligen Belastungen.

Damit ergibt sich die erweiterte Kostenvariable:

$$
Z^a=C^a+B^a
$$

Zur Berücksichtigung von Risikoaversion wird eine Kombination aus Erwartungswert und Conditional Value at Risk (CVaR) verwendet:

$$
J(a)=(1-\lambda)\mathbb{E}[Z^a]
+\lambda\operatorname{CVaR}_{0.95}(Z^a)
$$

Der Parameter $\lambda\in[0,1]$ steuert die Gewichtung besonders ungünstiger Kostenverläufe.

Die bevorzugte Alternative ist diejenige mit dem kleineren Wert von $J(a)$.

Zusätzlich werden finanzielle und nichtfinanzielle Ergebnisse getrennt ausgewiesen, um die Auswirkungen subjektiver Präferenzen transparent zu halten.

## 4. Modellannahmen

Das Basismodell beruht auf mehreren vereinfachenden Annahmen.

**Konstanter Entscheidungszeitraum.** Beide Alternativen werden über exakt 48 Monate betrachtet. Ein vorzeitiger Verkauf, Vertragsabbruch oder Fahrzeugwechsel ist zunächst ausgeschlossen.

**Vergleichbarer Mobilitätsbedarf.** Beide Fahrzeuge erfüllen denselben angenommenen Fahrbedarf. Unterschiede in Reichweite, Ladeinfrastruktur oder Nutzungseinschränkungen werden nur berücksichtigt, soweit sie explizit in Kosten- oder Belastungsgrößen übersetzt werden.

**Parametrisierte Preisprozesse.** Zukünftige Energiepreise werden durch stochastische Prozesse beschrieben. Ihre Parameter werden aus historischen Daten oder Szenarioannahmen abgeleitet.

**Zustandsabhängige Defekte.** Die Defektintensität hängt von Fahrzeugalter, Kilometerstand und einer latenten fahrzeugspezifischen Anfälligkeit ab.

**Monetarisierbarkeit nichtfinanzieller Belastungen.** Zeitaufwand und Stress werden durch individuelle Zahlungsbereitschaften approximiert. Dies setzt keine objektive Vergleichbarkeit subjektiver Belastungen zwischen verschiedenen Personen voraus.

**Rationalisierte Entscheidung.** Das Modell unterstellt, dass die betrachteten Alternativen anhand einer expliziten Zielfunktion bewertet werden können. Tatsächliche Kaufentscheidungen können zusätzlich durch Gewohnheiten, Emotionen und andere nicht modellierte Präferenzen beeinflusst werden.

## 5. Grenzen des Modells

### 5.1 Prognoseunsicherheit

Die zukünftige Entwicklung von Energiepreisen, Inflation und Gebrauchtwagenwerten ist grundsätzlich unsicher.

Stochastische Prozesse können historische Schwankungen und angenommene Trends abbilden, jedoch keine unerwarteten strukturellen Veränderungen zuverlässig vorhersagen. Dazu gehören geopolitische Krisen, regulatorische Eingriffe, technologische Umbrüche und grundlegende Veränderungen des Fahrzeugmarktes.

Insbesondere können historische Preisverteilungen unter veränderten Marktbedingungen ihre prognostische Aussagekraft verlieren.

**Die simulierten Wahrscheinlichkeiten sind daher modellbedingt und keine objektiv bekannten Wahrscheinlichkeiten zukünftiger Ereignisse.**

### 5.2 Begrenzte Aussagekraft von Zuverlässigkeitsdaten

Technische Zuverlässigkeit ist schwierig zu quantifizieren.

Öffentlich verfügbare Pannenstatistiken, Hauptuntersuchungsdaten und Reparaturberichte erfassen unterschiedliche Sachverhalte. Eine Panne ist nicht mit jeder reparaturbedürftigen Störung gleichzusetzen. Zudem können Fahrzeugalter, Wartungshistorie, Nutzungsprofil und Modellvariante erhebliche Unterschiede verursachen.

Besonders problematisch ist die Schätzung seltener, kostenintensiver Defekte, da für diese häufig nur wenige belastbare Beobachtungen vorliegen.

Das Modell kann daher die Defektwahrscheinlichkeit eines konkreten Einzelfahrzeugs nicht zuverlässig bestimmen.

### 5.3 Unsicherheit des individuellen Fahrzeugzustands

Bei einem Gebrauchtwagen sind frühere Nutzung, Wartung und technische Vorbelastung möglicherweise nur teilweise bekannt.

Ein latenter Anfälligkeitsparameter bildet diese Heterogenität statistisch ab, ersetzt jedoch keine technische Fahrzeugprüfung.

Die tatsächlichen Risiken eines einzelnen Fahrzeugs können deutlich von den modellierten Durchschnittswerten abweichen.

### 5.4 Subjektivität der Sorgenfreiheit

Die Monetarisierung von Sorgenfreiheit ist eine wesentliche methodische Einschränkung.

Der Wert einer Organisationsstunde oder eines unerwarteten Werkstattbesuchs ist individuell und kontextabhängig. Ein monetärer Belastungswert stellt keine objektiv messbare Fahrzeugeigenschaft dar.

Zudem besteht die Gefahr einer Doppelzählung, wenn beispielsweise Ersatzmobilität sowohl als finanzielle Ausgabe als auch vollständig als subjektiver Ausfallverlust berücksichtigt wird.

Die Ergebnisse müssen deshalb stets getrennt nach finanziellen Kosten und subjektiver Bewertung ausgewiesen werden.

### 5.5 Modellrisiko und Verteilungsannahmen

Die Verwendung von Poisson-Prozessen, Lognormalverteilungen und korrelierten Preisprozessen stellt eine mathematische Approximation dar.

Reale Defekte können zeitlich gehäuft auftreten, durch gemeinsame Ursachen entstehen oder nach Reparaturen veränderte Ausfallwahrscheinlichkeiten aufweisen.

Ebenso können extreme Marktbewegungen häufiger auftreten, als einfache Verteilungsmodelle nahelegen.

Die mathematische Präzision der Simulation darf deshalb nicht mit empirischer Genauigkeit verwechselt werden.

### 5.6 Vertrags- und fahrzeugspezifische Besonderheiten

Leasingbedingungen, Garantien, Förderprogramme, Versicherungsverträge und Rückgaberegelungen unterscheiden sich erheblich.

Das Modell kann diese Faktoren nur dann korrekt berücksichtigen, wenn die zugrunde liegenden Vertragsinformationen vollständig und zutreffend vorliegen.

Die tatsächliche Verfügbarkeit staatlicher Förderung ist gesondert zu prüfen.

### 5.7 Nicht berücksichtigte externe Effekte

Das Basismodell betrachtet primär die individuelle ökonomische Perspektive.

Umweltwirkungen, CO₂-Emissionen, Ressourcenverbrauch und gesellschaftliche Folgekosten werden nicht bewertet.

Eine gesamtgesellschaftliche Bewertung könnte deshalb zu anderen Ergebnissen führen als die individuelle Kostenoptimierung.

## 6. Validierung und Sensitivitätsanalyse

Die Aussagekraft des Modells hängt nicht allein von seiner mathematischen Formulierung, sondern wesentlich von der Qualität seiner Parameter ab.

Eine Validierung sollte daher auf mehreren Ebenen erfolgen.

Erstens müssen die deterministischen Kostenberechnungen anhand nachvollziehbarer Referenzrechnungen überprüft werden.

Zweitens sind die stochastischen Modelle gegen historische Beobachtungen zu testen, soweit geeignete Daten verfügbar sind.

Drittens muss untersucht werden, wie stark die Entscheidung von unsicheren Parametern abhängt. Besonders relevant sind Reparaturhäufigkeiten, Restwertentwicklung, Energiepreise, Fahrleistung und individuelle Belastungswerte.

Viertens sollte die Stabilität der Monte-Carlo-Ergebnisse gegenüber einer steigenden Simulationsanzahl geprüft werden.

Eine Entscheidung gilt im Rahmen des Modells als robuster, wenn sie unter einem breiten Spektrum plausibler Parameterannahmen unverändert bleibt.

Wechselt die bevorzugte Alternative bereits bei geringfügigen Parameteränderungen, ist das Ergebnis als sensitiv und nicht als eindeutige Handlungsempfehlung zu interpretieren.

## 7. Erwarteter Erkenntnisgewinn

Der wesentliche Beitrag des Modells liegt nicht in einer vermeintlich exakten Vorhersage der zukünftigen Autokosten.

Vielmehr soll es die Entscheidungsstruktur transparent machen.

Das Modell ermöglicht insbesondere:

- Die Schätzung erwarteter finanzieller Gesamtkosten und ihrer Unsicherheit.
- Die Quantifizierung möglicher extremer Kostenverläufe.
- Die Gegenüberstellung von Reparaturrisiken und vertraglicher Kostenplanbarkeit.
- Die Bewertung des persönlichen Nutzens geringerer organisatorischer Belastung.
- Die Identifikation von Break-even-Bedingungen für Fahrleistung, Energiepreise und Leasingraten.
- Die Untersuchung, unter welchen Annahmen sich die bevorzugte Alternative verändert.

Ein zentraler Erkenntnisgewinn besteht darin, dass die wirtschaftlich günstigste Alternative nicht notwendigerweise die Alternative mit dem geringsten erwarteten finanziellen Aufwand ist.

Eine höhere, aber planbarere Kostenstruktur kann für risikoaverse Personen ökonomisch rational sein, sofern die zusätzlichen Kosten durch den individuellen Nutzen der Risikoreduktion und geringeren Belastung gerechtfertigt werden.

## 8. Fazit

Das vorgeschlagene Modell erweitert einen klassischen Fahrzeugkostenvergleich um stochastische Zukunftsentwicklungen, technische Zuverlässigkeit, finanzielle Risiken und individuelle Präferenzen.

Die Monte-Carlo-Methodik ermöglicht es, nicht nur erwartete Kosten, sondern ganze Verteilungen möglicher Ergebnisse zu analysieren. Durch die getrennte Erfassung finanzieller und nichtfinanzieller Belastungen wird insbesondere der persönliche Wert von Planbarkeit und Sorgenfreiheit explizit sichtbar.

Die Aussagekraft bleibt jedoch durch Datenqualität, Modellannahmen, Prognoseunsicherheit und subjektive Bewertungsparameter begrenzt.

**Das Modell ist daher als Instrument zur strukturierten Entscheidungsunterstützung zu verstehen, nicht als Prognosesystem mit Anspruch auf Gewissheit.**

Sein primärer Nutzen besteht darin, die Voraussetzungen einer wirtschaftlich sinnvollen Entscheidung offenzulegen und zu zeigen, wie empfindlich das Ergebnis auf veränderte Annahmen reagiert.

---

*Schlüsselbegriffe: Total Cost of Ownership, Monte-Carlo-Simulation, stochastische Prozesse, Zuverlässigkeitsmodellierung, Risikoaversion, Conditional Value at Risk, Mobilitätsökonomie, Entscheidungsanalyse.*
