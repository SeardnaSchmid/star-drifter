# Graph Report - star-drifter  (2026-12-06)

## Corpus Check
- 5 files · ~2,285 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 75 file(s) not represented in the graph (top: .uid 32, .gd 24, .gdshader 8)
- WARNING: 75 of 84 files seen (89%) have no supported extractor and are missing from this graph entirely. It may look complete while representing only part of the codebase.

## Summary
- 24 nodes · 24 edges · 4 communities (2 shown, 2 thin omitted)
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `71845cad`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- analyze_flight.py
- Solarhafen → Relaisstation (12 km) · Soll/Ist-Protokoll
- CLAUDE.md
- deploy.sh

## God Nodes (most connected - your core abstractions)
1. `Solarhafen → Relaisstation (12 km) · Soll/Ist-Protokoll` - 10 edges
2. `main()` - 5 edges
3. `parse()` - 2 edges
4. `pct()` - 2 edges
5. `Geometrie (R)` - 1 edges
6. `1 · Geradeausblick Highway (entscheidend) – Aufnahme `highway_geradeaus.mp4`` - 1 edges
7. `2 · Seitenblick – Aufnahme `highway_seitenblick.mp4`` - 1 edges
8. `3 · Freier Cruise (225 m/s)` - 1 edges
9. `4 · Ablegen, Ankunft, Verbindungen` - 1 edges
10. `5 · Atmosphärische Objektsichtweite (`sight_ranges.gd`)` - 1 edges

## Surprising Connections (you probably didn't know these)
- None detected - all connections are within the same source files.

## Import Cycles
- None detected.

## Communities (4 total, 2 thin omitted)

### Community 0 - "analyze_flight.py"
Cohesion: 0.33
Nodes (3): main(), parse(), pct()

### Community 1 - "Solarhafen → Relaisstation (12 km) · Soll/Ist-Protokoll"
Cohesion: 0.18
Nodes (10): 1 · Geradeausblick Highway (entscheidend) – Aufnahme `highway_geradeaus.mp4`, 2 · Seitenblick – Aufnahme `highway_seitenblick.mp4`, 3 · Freier Cruise (225 m/s), 4 · Ablegen, Ankunft, Verbindungen, 5 · Atmosphärische Objektsichtweite (`sight_ranges.gd`), 6 · Draufsicht auf dem Highway (`highway_view.gd`, Standard an), 7 · Gravitationsradar (`gravity_radar.gd`), Geometrie (R) (+2 more)

## Knowledge Gaps
- **2 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Not enough signal to generate questions. This usually means the corpus has no AMBIGUOUS edges, no bridge nodes, no INFERRED relationships, and all communities are tightly cohesive. Add more files or run with --mode deep to extract richer edges._