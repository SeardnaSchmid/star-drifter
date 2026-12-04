# Graph Report - star-drifter  (2026-11-28)

## Corpus Check
- 4 files · ~793 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 24 file(s) not represented in the graph (top: .uid 8, .gd 7, .tscn 4)
- WARNING: 24 of 29 files seen (83%) have no supported extractor and are missing from this graph entirely. It may look complete while representing only part of the codebase.

## Summary
- 13 nodes · 14 edges · 4 communities (0 shown, 4 thin omitted)
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `81a8a48c`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- analyze_flight.py
- main
- CLAUDE.md
- deploy.sh

## God Nodes (most connected - your core abstractions)
1. `main()` - 5 edges
2. `parse()` - 2 edges
3. `pct()` - 2 edges
4. `deploy.sh script` - 1 edges
5. `Summarise Star Drifter flight telemetry from logcat. Usage: adb logcat -d |…` - 1 edges
6. `graphify` - 1 edges

## Surprising Connections (you probably didn't know these)
- `main()` --calls--> `parse()`  [EXTRACTED]
  tools/analyze_flight.py → tools/analyze_flight.py  _Bridges community 0 → community 1_

## Import Cycles
- None detected.

## Communities (4 total, 4 thin omitted)

## Knowledge Gaps
- **4 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `main()` connect `main` to `analyze_flight.py`?**
  _High betweenness centrality (0.045) - this node is a cross-community bridge._