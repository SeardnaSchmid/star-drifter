# Solarhafen → Relaisstation (12 km) · Soll/Ist-Protokoll

Stand 2026-12-06. **R** = gerechnet, **F** = geflogen (Bot `tools/route_trial.gd`, echter Flugcode über
Maus-/Tasten-Eingaben, 60 fps fix, Patrouillenfregatte, Referenz-Tuning 100/150/225 m/s, Bremse 16,5 m/s²).
Kein menschlicher Pilot. Gespeichertes Profil weicht ab (Boost 135, Cruise 175, Lateral 20,6) – Läufe nutzen
Referenz ohne Speichern. Start: gleicher Liegeplatz, Abdocken t 3,4 s, erster Schub t 3,47 s.
Ziel = ≤ 30 m um Anflugbake (150 m vor Relais) bei ≤ 40 m/s.

## Geometrie (R)

| | Soll | Ist |
|---|---|---|
| Startring → Ausfahrtring | 12 km | 12 000 m (Startring 192 m vor Hafen, Ausfahrt 390 m vor Relais) |
| Ringtakt | ~4 s bei voller Fahrt (Nachtrag) | 7 Abschnitte à 1714 m = 4,08 s @ 420 m/s |
| Wegstation „Mira“ | 5–7 km n. Einfahrt, 700–1000 m seitlich | 6 km, 850 m rechts (Ost); Habitatring, Solarflügel, Dockarm, roter Mast |
| Relais versetzt | Verbindungen erhalten | Asteroidenstation + Sprungtor Nord −9182 m z mitverschoben; Testbucht-Spur jetzt ~12 km |

## 1 · Geradeausblick Highway (entscheidend) – Aufnahme `highway_geradeaus.mp4`

| | Soll | Ist (F) |
|---|---|---|
| Ring zu Ring (Gate-Ebene) | – | **29,57 s**; Takt 4,23 / 4,08 ×5 / 4,93 s (letzter = Ausbremsen) |
| Schub → Anflugbake | – | **35,7 s** |
| Kamerawechsel | weich, Schiff unteres Drittel | Dolly-Zoom 1,6 s, ruhig ab t 7,15 (1,0 s n. Startring); Schiff Median 70 % Bildhöhe |
| Ruhephase | ≥ 20 s ohne Pflichteingabe | t 7,15 → 32,75 = **25,6 s** |
| Gleiche Ferne über mehrere Ringe | ja | Nebel 100 % der Fahrt im Bild, am Stück 28,6 s; Ringplanet 100 % |
| Ringe durch Ring sichtbar | ja | Ø 3,8 Ringe voraus im Bild |
| Zeit zum Schauen vor Ausfahrt | reicht | Relais dominiert erst 3 s vor Ausfahrtring |

**Was die Weite zeigt:** Ringkette läuft zum Fluchtpunkt in der blauvioletten Nebelwand zusammen; Nebel +
Ringplanet (oben links) bleiben fest, während Ringe alle 4 s vorbeiziehen → Bewegung gegen stehende Ferne;
Wegstation als kleine Silhouette rechts am Horizont ab Einfahrt (5,7 km), wächst langsam, zieht ab t 19 seitlich weg.
**Ankunft dominiert** ab t 32,75 (Relais 1,27 km, ≥ 8 % Bildhöhe), Pylon-Tor + Station füllen Bildmitte, ~3 s vor Ausfahrt.

## 2 · Seitenblick – Aufnahme `highway_seitenblick.mp4`

| | Soll | Ist (F) |
|---|---|---|
| Station aus Geradeausblick entdeckt | ja | im Bild t 7,15 (5,7 km), Sensor t 12,5 (3,5 km) |
| Folgen | ≥ 4 s | Blick rechts t 8,65 → 13,65 = **5,0 s** (Maus zur Seite) |
| Rest vor Ausfahrt | ≥ 5 s | 8,9 km = **21 s** |
| Schiff hält Kurs | ja | Spur unverändert, 0 Kollisionen, gleiche Zeiten wie Lauf 1 |

## 3 · Freier Cruise (225 m/s)

| | Soll | Ist (F) |
|---|---|---|
| Gesamt Schub → Bake | ~1 min (Ref. 0:35–1:35) | **66,1 s** |
| Station bemerkt | – | im Bild 6,7 s n. Schub (5,8 km); passiert 31,8 s n. Schub, 1 km seitlich |
| Relais wird Nahziel | – | erst 64,5 s n. Schub (255 m) – Cruise-Kamera höher/weiter, Relais wirkt lange klein |

## 4 · Ablegen, Ankunft, Verbindungen

| | Soll | Ist (F) |
|---|---|---|
| A_front 32 m/s | Frachter 5–8 s vorher erkennbar | 5,3 s, Abstand 47 m, 0 Kollisionen |
| A_behind 30 m/s | flugbar | kreuzt 28 m hinter Heck, 0 Kollisionen |
| Ankunft | Zeit zum Ausrichten/Bremsen | Ausfahrt 87 m/s, 400 m bis Relais, Bake nach 3,45 s bei 39,9 m/s |
| Alle 10 Highway-Richtungen (Trial L) | fahrbar | alle eingefädelt, Ausfahrt ≤ 2,7 m genau, 0 Kollisionen; Hafen↔Relais 30,2 s, Relais↔Asteroid 9,7 s, Relais↔Nordtor 8,1 s, Testbucht↔Relais 27,7 s |
| Konvoi erreicht Wegpunkt | ja | Relais-Wegpunkt nach **35,8 min** (Frachter-Katalogtempo 5,5 m/s; vorher ~10 min) |

## 5 · Atmosphärische Objektsichtweite (`sight_ranges.gd`)

Prüfbild: 1280×720, Normalflug-Kamera (Highway: hinten 58 / hoch 22 / Neigung 7° / FOV 62°;
Cruise: 100 / 45 / 14° / 58°). Distanz ab Pilotenauge; Draufsicht/Karte unberührt
(Kameraabstand zum Schiff wird aufgeschlagen). Renderer gl_compatibility → Dither-Distanz-Fade,
Modell und Lampen eines Teils blenden gemeinsam. Planet, Sterne, Nebel: immer.

| Klasse | voll sichtbar bis | weg ab | Übergang |
|---|---|---|---|
| Highway-Ring Plasma-Kontur | 4,4 km | 5,2 km | 800 m (1,9 s @ 420) |
| Highway-Ring Rahmen/Lampen | 1,0 km | 1,5 km | 500 m |
| Station Lichtpunkte (Proxy) | 5,9 km → Übergabe ans Modell 0,8–1,4 km | 6,5 km | 600 m |
| Station Form (Spine, Rad, Flügel, Dockarm) | 2,6 km | 3,4 km | 800 m |
| Station Details (Fenster, Lampen, Dock) | 0,8 km | 1,2 km | 400 m |
| Wrack Form / Details | 3,2 / 1,0 km | 4,0 / 1,5 km | 800 / 500 m |
| Frachter | 1,9 km | 2,5 km | 600 m |
| Kleinschiff (Eskorte) | 1,1 km | 1,5 km | 400 m |

Vorbeiflug Wegstation Mira (F4 → 6 `station`, 225 m/s gerade, 250 m Passage, Screenshots):
- 6,7 km nichts · **~6,3 km zuerst bemerkt** (3 Lichtpunkte rot/warm/grün)
- **~3,0 km Form erkennbar** (Mast + Flügel, 2,5 km klar)
- **~1,0 km Dock-Details** (Lampen, Dockarm; 430 m voll)
- Abflug: gleiche Schwellen (rein distanzbasiert, keine Hysterese); Kamera blickt nach vorn → nicht im Bild geprüft.

Ringabstand: Auftrag nennt 750 m (4–6 Ringe voraus), aktuell 1714 m (4 s-Takt, Nutzerwunsch) →
3 Konturen voraus. Nicht geändert.

Schnellcheck: `godot --path . --resolution 1280x720 res://konvoi.tscn -- --scene=station --shots=8,20,30,38 --shot-dir=/tmp/x`
(Szenen über F4 / `--scene=`: hafen, ablegen, einfahrt, highway, wegstation, station, relais, wrack, testbucht). Schalter F1 → Anzeige → „Sichtweiten nach Objektklasse“.

## 6 · Draufsicht auf dem Highway (`highway_view.gd`, Standard an)

Verfolgerkamera ersetzt durch die normale Draufsicht (Winkel/Ausrichtung unverändert):
- Zoom +30 % Bildbreite bei 420 m/s, gekoppelt an Ist-Tempo (ab 150 m/s), weich (~0,7 s), zurück beim Bremsen.
- Vorlauf: 60 % des Bildes vor dem Schiff / 40 % dahinter, nur bei Tempo.
- Tiefe: nahe Partikelschicht zieht 1,7× schneller als die Flugebene; Nebel kaum (Sky-Drift).
- Optional F1 → Anzeige „Geschwindigkeitsschlieren“: nahe Partikel + Staub leicht in Flugrichtung verwischt; Schiff, Ringe, Station scharf.
- Verfolgeransicht + Tunneleffekt weiter über F1 → Anzeige „Highway/Cruise in Draufsicht“ aus.

Prüfung (Screenshots 1280×720, `--scene=einfahrt --press=F@0.5`, `--scene=highway [--streaks]`):
- Einfädeln 94 → 420 m/s in ~2 s: Schiff wird kleiner und rückt nach unten (59 % voraus gemessen).
- Wegstation Mira bei ~10 s: **nicht im Bild** – 850 m seitlich, halbe Bildbreite ~500 m (Nahradar zeigt sie).
- Ringe: einer pro 4 s, je ~1,5 s sichtbar.

## 7 · Gravitationsradar (`gravity_radar.gd`)

Ersetzt den alten Kontaktring (pilot_hud, 88 px, entfernt; Nahradar-Fenster bleibt). Weiter Ring um das
Schiff (30 % der kürzeren Bildschirmseite, min. 120 px, mind. 12 px außerhalb Geschützring/Schildblase),
kein durchgezogener Kreis. Feste radiale Strichplätze rundum (2 px, Abstand 5,5 px, hellblau-weiß);
jede Masse hellt die Plätze um ihre Bildschirmpeilung auf. Überlagern sich Massen, zeigt jeder Platz nur
den stärksten Wert (Maximum) → Überlagerung und Anzahl nicht erkennbar, nur belegte Richtungen.
Alle belegten Striche einheitlich (13 px, Alpha 0,85, keine spitzen Enden); Nähe nur als Breite. Mit Nähe: Bündel 3° → 16°,
Ein-/Ausblenden weich (4/s).

| Quelle | erste Erfassung |
|---|---|
| Solarhafen, Relaisstation | 5,0 km |
| Wegstation Mira, Asteroidenstation, Kühlmitteldepot | 4,0 km |
| Sprungtor Nord, Sperrtor Ost, Testbucht | 3,0 km |
| Kreuzerwrack / Wrackfeld | 3,0 / 2,5 km |
| Boje B, Anflugbake | 1,2 km |
| Gegner-Frachter, Verkehrsfrachter / Eskorte (nur lebend + sichtbar) | 1,5 / 0,9 km |
| alle Asteroiden (Gruppen 450 m, kein Mindestradius) | 0,6–2,6 km (400 + 30·r) |
| Ringträger (je 2 pro Highwayring, einzeln) | 0,7 km |

Plasmaring selbst und Planet: kein Signal. Schalter F1 → Anzeige „Gravitationsradar am Schiffsring“.

Prüfung: Clip `clips/radar_station_vorbeiflug.mp4` (20 s, Highway 420 m/s, 1920×1080, Draufsicht):
Mira-Bogen vorn rechts (4–9 s) → rechts querab (10,7 s) → hinten rechts (12,5–15 s), ein ruhiges Signal.
Erste sichtbare Erfassung ~3,8 km → ~8,8 s bis querab. Szenen `radar` (Stand, Station rechts) und
`asteroiden` (Feld-Vorbeiflug 120 m/s): Peilungen stimmen; im Feld 4–5 Bögen → voll, aber getrennt.
Nach Umbau auf alle Massen erneut radar/asteroiden/highway geprüft: nur noch ein Ring, keine Fehler.

## 8 · Drei Ebenen: Ring, Nahradar, Sektorkarte (nach C-Beams-Analyse)

- **Ring** (`gravity_radar.gd`): Helligkeit wieder mit Nähe (0,35 → 1), Überlagerung weiter per Maximum.
  **Rot nur bei Kollisionskurs**: nächster Annäherungspunkt in ≤ 8 s und Abstand < Körperradius + Schild + 25 m
  (Asteroiden mit echtem Radius, Schiffe 25 m inkl. Eigenbewegung, Ringträger 18 m). Stationen/Tore/Baken
  warnen nie (Andocken). Ring bleibt der weite Ring aus 7, nicht am Schildrand (Nutzerentscheidung).
- **Nahradar** (`pilot_hud.gd`): Asteroiden als dezente Kontur in echter Größe (min. 1,6 px).
  Kreuzerwrack und Wrackfeld als goldenes `?`, bis man einmal auf 700 m heran war.
- **Sektorkarte** (`sector_survey.gd`, neu): Raster 200 m, alles im Umkreis 1,5 km um das Schiff wird
  aufgedeckt und bleibt offen; Rest unter dunklem Schleier (Alpha 0,86). Stationsnamen bleiben lesbar.
  Schiffe werden nicht gespeichert (nur live in der 3D-Szene).

Abnahmeszene `abnahme` (F4): Vorbeiflug 120 m/s, Feld rechts; 9 s Kurs auf Fels; 11,5 s weg nach NO mit
320 m/s; Karte mit Tab. Ergebnis (`--shots=4,8,10,11,13,20,24 --press=Tab@22`):
- 4–8 s: Feldbögen wandern vorn rechts → rechts → hinten rechts, normale Farbe.
- 10–11 s: Bogen Richtung Fels rot; 13 s nach Abdrehen wieder normal; 20 s Feldbögen weg.
- 24 s Karte: aufgedeckter Streifen um die Flugbahn bei der Asteroidenstation, Rest verschleiert.
- Nahradar: im Feld nur 2 Felsen in 1,5 km (Feld dünn besetzt) → „mehrere Felsen + Lücke“ nur schwach erkennbar.

## 9 · Nachtrag 2026-12-10: Sektor-Geometrie, Twin-Gates, Lane-Frame

Neuer Sektor (`levels/sector_solar.tres`): Stopps auf der Karte, Relais-Lane 16° westlich von
Nord, Twin-Carriageways ±70 m, Tore als solide Doppeltore mit Brücke (`builders/highway_builder.gd`,
Entwurf `docs/design/highway-tor.md`). Die Route Solarhafen→Relais ist über `levels/`+`builders/`
gebaut; alle Offsets der Route (Freie Linie, Wrack, Bake, Hafenverkehr) sind in den Lane-Frame
rotiert (Soll-Geometrie §R unverändert: Wrack 1700 m voraus/700 m rechts, Bake 150 m vor Relais
auf der Achse, Wegstation 6000/850).

- **Gate-Offset pro Link** (`LinkDef.gate_offset`): Die Kühlmitteldepot-Gates sitzen bei 390 m
  statt 192 m — bei 192 m überlappen sich die beiden Hafen-Gatepaare, und die Relais-Fahrspur
  streifte die Westring-Platte des Depot-Tors (Kollision auf der Spur). Jetzt entflochten.
- **Trial-Pilot (`tools/route_trial.gd`) lane-frame**: Freie-Linie-Folgen, Anflug-Carrot und
  alle Ebenen-Checks in Achsen-Koordinaten. Die Tore sind solide: Anflug kreuzt jede Ebene in
  der West-Öffnung (Carriageway −70 m) und wechselt erst hinter dem Ausfahrtsring auf die Bake.
  Am Dock: Nord-Austritt kreuzt die Startring-Ebene bei +55 m in der Ost-Öffnung — ein
  Seitenschwung ist in den 190 m nicht zu schaffen. Der Trial setzt `highway_view.topdown=false`
  (sonst bleibt die Travel-Cam aus, je nach gespeichertem Profil).
- Kollisionsberichte nennen jetzt das Hindernis (`sandbox_impacts.last_hit`).

Ergebnisse (0 Kollisionen, Referenz-Tuning, Topdown aus):

| Trial | Ergebnis |
|---|---|
| A_front | vor dem Frachter, Entscheidung 4,3 s, Gap 6,2 m (Metrik, reale Formen frei) |
| A_behind | hinter dem Frachter, Gap 31,6 m |
| B (frei) | Bake bei 69,4 s ab Schub; Station im Bild 6,6 s, passiert bei ~31 s |
| C (Highway) | Gate-Gate 30,1 s, Ringtakt 4,15–4,32 s, Bake 39,2 s ab Schub |
| C_look | Travel-View 7,25 s; Station 5,7 km im Bild, Blick-Folge 5,0 s; Schiff Median 70 %; Nebel 100 %/29,1 s am Stück |
| D | Wrack bemerkt 4,4 s, besucht 12,5 s, Bake 95,2 s |
| L | alle 10 Lanes eingefädelt, Ausfahrt ≤2,7 m genau, 0 Kollisionen; Konvoi-Wegpunkt s. „Offen“ |

## Offen

- Konvoi-Laufzeit ×3,5 durch neue Distanz – Tempo oder Startpunkt anpassen? (nicht geändert)
- Freier Cruise: Relais wird spät dominant; ggf. Cruise-Kamera tiefer.
- Sichtweiten: kein durchgehender 20-s-Clip (Aufnahme ausstehend, nur auf Nachfrage); Proxy-Lichter sind eckig.
- Draufsicht: Station Mira außerhalb des Bildes → näher an die Lane (≈450 m) oder stärker herauszoomen?
- Radar: Schild + Geschütz im Kampf mit Radar nicht geprüft (kein Gefecht auf der Route); Zoomwechsel nur indirekt (Highway-Zoom).
- Karte: Wrackfeld/Kreuzerwrack beschriftet, obwohl im Nahradar noch `?` → Kartenlabels erst nach Identifizierung?
- Karte: Szenen-Teleport (F4) deckt den Hafen nicht auf; Erkundung bleibt über Neustart erhalten.
- Kein Mensch-Test (Reaktion, Maus) mit gespeichertem Profil.

Reproduzieren: `godot --headless --path . --fixed-fps 60 res://tools/route_trial.tscn -- --trial=C`
(Trials A_front, A_behind, B, C, C_look, D, L). Aufnahme: `--resolution 1280x720 --write-movie out.avi` vor der Szene.
