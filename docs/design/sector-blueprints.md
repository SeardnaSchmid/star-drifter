# Stardrifter · Fünf Sektor-Blueprints

Jede Skizze ist ein eigener Entwurf für Stardrifter. Die verlinkten Freelancer-Karten dienen als räumliche Referenz. Eine dicke Linie ist ein öffentlicher Highway, eine gepunktete Linie ein möglicher Freiflug. Die gepunktete Linie dient dem Leveldesign und bleibt auf der anfänglichen Spielerkarte unsichtbar. Ein Tor oder Sprungloch trägt den Namen des Sektors auf der anderen Seite. Die Kilometerangabe an jeder Kante ist die geplante einfache Strecke zwischen den Knotenmitten. Für Freiflug gilt der direkte Kurs ohne Suchmanöver. Die Zeichnungen sind schematisch. Alle Zahlen sind Entwurfswerte für Stardrifter.

## 1 · Hafen mit Ringroute

Ein Konvoi kann an der Werft vorbei zum Außentor fliegen oder den Weg über das Relais nehmen. So entsteht auch innerhalb des öffentlichen Netzes eine echte Routenwahl. Das Wrack liegt außerhalb des Rings. Ein auslaufendes Trümmerband bei der Werft weist in seine Richtung.

```mermaid
flowchart TD
    A[Eingangstor] ===|12 km| H[Heimathafen]
    H ===|5 km| W[Werft]
    H ===|4 km| R[Relais]
    W ===|5 km| T[Außentor]
    R ===|4 km| T
    W -. 2,5 km · Trümmerband .- X[Wrack]
```

[Referenzkarte · New York](https://fl-guide.de/systems.php?id=1)

## 2 · Bergbaustich mit Hinterausgang

Die Mine begründet den öffentlichen Stich. Hinter ihr verdichtet sich das Erzfeld. Wer den Frachtern bis zur Mine folgt und von dort ins Feld fliegt, kann einen zweiten Ausgang aus dem Sektor entdecken.

```mermaid
flowchart TD
    A[Westtor] ===|12 km| U[Umschlagstation]
    U ===|5 km| B[Osttor]
    U ===|4 km| M[Mine]
    M -. 3 km · Erzfeld .- V[Verstecktes Depot]
    V -. 2 km · Freiflug .- J[Sprungloch]
```

[Referenzkarte · Colorado](https://fl-guide.de/systems.php?id=2)

## 3 · Doppelzentrum mit Versorgungskorridor

Zwischen Hafen und Forschungsstation verläuft die Versorgungslinie. Ein beschädigter Peilsender am Verbraucherende führt in ein Trümmerfeld. Das Wrack belohnt einen Abstecher auch dann, wenn der Spieler anschließend zur selben Station zurückkehrt.

```mermaid
flowchart TD
    A[Einreisetor] ===|4 km| P[Planetenhafen]
    P ===|5 km| B[Grenztor]
    P ===|12 km| F[Forschungsstation]
    F ===|3 km| K[Versorgungskai]
    F -. 2,5 km · Peilsignal .- X[Wrack im Trümmerfeld]
```

[Referenzkarte · California](https://fl-guide.de/systems.php?id=4)

## 4 · Transit mit verborgenem Parallelweg

Der öffentliche Verkehr bündelt sich am Freihafen. Eine zweite Route umgeht den Hafen durch den Nebel. Schmugglerschiffe, die vor dem Hafen aus der Lane ausscheren, geben dem Spieler einen beobachtbaren Hinweis.

```mermaid
flowchart TD
    A[Westtor] ===|12 km| H[Freihafen]
    H ===|5 km| B[Osttor]
    A -. 6 km · Nebelrand .- D[Verdeckter Ankerplatz]
    D -. 7 km · Nebelpassage .- B
    D -. 3 km · Freiflug .- J[Sprungloch]
```

[Referenzkarte · Magellan](https://fl-guide.de/systems.php?id=5)

## 5 · Industrieknoten mit zwei Arten von Ausgängen

Die Zielnamen Edinburgh und Dublin illustrieren die beiden Ebenen. Innerhalb des Sektors fliegt man zwischen Tor, Hafen und Raffinerie. Erst der Durchflug durch das Tor oder das Sprungloch wechselt den Sektor. Die Skizze ist ein Stardrifter-Entwurf mit diesen Zielnamen.

```mermaid
flowchart TD
    E[Tor nach Edinburgh] ===|5 km| P[Industriehafen]
    P ===|4 km| N[Tor nach New London]
    P ===|12 km| R[Raffinerie]
    R ===|4 km| M[Erzterminal]
    R -. 3 km · schwaches Signal .- D[Depot im Staubfeld]
    D -. 2 km · Freiflug .- J[Sprungloch nach Dublin]
```

[Referenzkarte · Leeds](https://fl-guide.de/systems.php?id=19)

## Routendistanzen

| Sektor | Vergleichbare Strecke | Highway | Freiflug | Gesamt |
|---|---|---:|---:|---:|
| Hafen mit Ringroute | Heimathafen → Werft → Außentor | 10 km | – | 10 km |
| Hafen mit Ringroute | Heimathafen → Relais → Außentor | 8 km | – | 8 km |
| Bergbaustich | Westtor → Umschlagstation → Mine → Depot → Sprungloch | 16 km | 5 km | 21 km |
| Versorgungskorridor | Planetenhafen → Forschungsstation → Wrack → Forschungsstation | 12 km | 5 km | 17 km |
| Transit | Westtor → Freihafen → Osttor | 17 km | – | 17 km |
| Transit | Westtor → Ankerplatz → Osttor | – | 13 km | 13 km |
| Industrieknoten | Edinburgh-Tor → Industriehafen → Raffinerie → Depot → Dublin-Sprungloch | 17 km | 5 km | 22 km |

Im Spiel erzeugt **F1 → Szenen → Neues Zufallsgebiet** einen Sektor. Die Karte (Tab) zeigt Muster und Seed. Für denselben Sektor erneut starten mit `godot -- --seed=42`. Ein Seed bestimmt Muster, Spiegelung, Drehung, Größenfaktor (94–106 %) und Streufelder. Die Karte zeigt die tatsächlich erzeugten Streckenlängen. Gepunktete Freiflugstrecken werden kartiert, sobald beide Endpunkte bekannt sind.

## Ableitung für den Generator

1. **Nachbarsektoren zuerst festlegen.** Jeder Übergang braucht ein Ziel und einen passenden Ankunftspunkt auf der Gegenseite. Zwei Übergänge können denselben Nachbarn erschließen.
2. **Ein Streckenmuster wählen.** Ring, Stich, Versorgungskorridor oder Parallelweg bestimmt die Nachbarschaften. Erst danach Positionen, Abstände und Orientierung würfeln. Öffentliche Pflichtziele müssen über das Highway-Netz erreichbar sein.
3. **Freiflug räumlich gestalten.** Ein verstecktes Ziel bekommt einen Hinweis, einen Suchraum und einen Anlass für den Umweg. Für eine Abkürzung zwei Anschlüsse vorsehen, für ein Bergungsziel genügt ein Zugang.
4. **Entdeckbarkeit aus dem Flugweg prüfen.** Bei einem geheimen Depot muss der kürzeste Abstand zum gesamten regulären Flugkorridor größer als die wirksame Aufdeckungsreichweite sein. Der Hinweis darf beim Vorbeiflug sichtbar werden. Ein Wrack als Blickfang darf ausdrücklich näher liegen.
5. **Spielerkarte aus dem Wissensstand ableiten.** Bekannte Highways und Tore einzeichnen. Ein Signal markiert zunächst nur einen Suchraum. Erst die Entdeckung enthüllt das konkrete Ziel. Freiflug bleibt auch nach der Entdeckung Freiflug.

Im aktuellen Projekt liefert `levels/sector_generator.gd` bereits Stopps, Verbindungen und Positionen. `sector_survey.gd` deckt entlang der Flugspur einen Radius von 1.500 m auf. Bei der Erzeugung die Kartenfläche auch um abseits gelegene Entdeckungen erweitern, wenn diese über den heutigen Rand um die Stopps hinausreichen.
