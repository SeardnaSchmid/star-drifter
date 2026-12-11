# Graph Report - star-drifter  (2026-12-11)

## Corpus Check
- 7 files · ~4,485 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 126 file(s) not represented in the graph (top: .uid 53, .gd 43, .gdshader 12)
- WARNING: 126 of 141 files seen (89%) have no supported extractor and are missing from this graph entirely. It may look complete while representing only part of the codebase.

## Summary
- 42 nodes · 40 edges · 6 communities (4 shown, 2 thin omitted)
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `87622811`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- analyze_flight.py
- Solarhafen → Relaisstation (12 km) · Soll/Ist-Protokoll
- CLAUDE.md
- deploy.sh
- Arbeitsanweisung für die Highway-Tore
- Stardrifter · Fünf Sektor-Blueprints

## God Nodes (most connected - your core abstractions)
1. `Solarhafen → Relaisstation (12 km) · Soll/Ist-Protokoll` - 12 edges
2. `Stardrifter · Fünf Sektor-Blueprints` - 8 edges
3. `main()` - 5 edges
4. `Arbeitsanweisung für die Highway-Tore` - 5 edges
5. `parse()` - 2 edges
6. `pct()` - 2 edges
7. `graphify` - 1 edges
8. `Tuning parameters` - 1 edges
9. `Summarise Star Drifter flight telemetry from logcat. Usage: adb logcat -d |…` - 1 edges
10. `1 · Geradeausblick Highway (entscheidend) – Aufnahme `highway_geradeaus.mp4`` - 1 edges

## Surprising Connections (you probably didn't know these)
- None detected - all connections are within the same source files.

## Import Cycles
- None detected.

## Communities (6 total, 2 thin omitted)

### Community 0 - "analyze_flight.py"
Cohesion: 0.33
Nodes (3): main(), parse(), pct()

### Community 1 - "Solarhafen → Relaisstation (12 km) · Soll/Ist-Protokoll"
Cohesion: 0.15
Nodes (12): 1 · Geradeausblick Highway (entscheidend) – Aufnahme `highway_geradeaus.mp4`, 2 · Seitenblick – Aufnahme `highway_seitenblick.mp4`, 3 · Freier Cruise (225 m/s), 4 · Ablegen, Ankunft, Verbindungen, 5 · Atmosphärische Objektsichtweite (`sight_ranges.gd`), 6 · Draufsicht auf dem Highway (`highway_view.gd`, Standard an), 7 · Gravitationsradar (`gravity_radar.gd`), 8 · Drei Ebenen: Ring, Nahradar, Sektorkarte (nach C-Beams-Analyse) (+4 more)

### Community 4 - "Arbeitsanweisung für die Highway-Tore"
Cohesion: 0.33
Nodes (5): 1. Gemeinsamen Ring bauen, 2. Doppeltor für den Two-Way-Highway zusammensetzen, 3. Einzeltor für den One-Way-Highway bauen, 4. Ergebnis im Spiel prüfen, Arbeitsanweisung für die Highway-Tore

### Community 5 - "Stardrifter · Fünf Sektor-Blueprints"
Cohesion: 0.22
Nodes (8): 1 · Hafen mit Ringroute, 2 · Bergbaustich mit Hinterausgang, 3 · Doppelzentrum mit Versorgungskorridor, 4 · Transit mit verborgenem Parallelweg, 5 · Industrieknoten mit zwei Arten von Ausgängen, Ableitung für den Generator, Routendistanzen, Stardrifter · Fünf Sektor-Blueprints

## Knowledge Gaps
- **2 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Not enough signal to generate questions. This usually means the corpus has no AMBIGUOUS edges, no bridge nodes, no INFERRED relationships, and all communities are tightly cohesive. Add more files or run with --mode deep to extract richer edges._