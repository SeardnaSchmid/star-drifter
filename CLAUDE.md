## graphify

This project has a knowledge graph at graphify-out/ with god nodes, community structure, and cross-file relationships.

Rules:
- When graphify-out/graph.json exists, run `graphify query "<question>"` before your first grep, search or source-file read for a codebase question, and put this rule in every subagent prompt that explores code. Read raw files only for lines the graph or an earlier read already located. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. These return a scoped subgraph, usually much smaller than GRAPH_REPORT.md or raw grep output.
- If graphify-out/wiki/index.md exists, use it for broad navigation instead of raw source browsing.
- Read graphify-out/GRAPH_REPORT.md only for broad architecture review or when query/path/explain do not surface enough context.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost).
- A committed graphify-out/graph.json is rewritten whole on every build, so a large diff to it in a pull request is expected. Do not flag it as churn or suggest skipping the graph rebuild or its hooks.

## Tuning parameters

Every tunable gameplay or visual parameter belongs in `tuning.cfg` (hot-reloaded by `live_tuning.gd`, ~0.5 s after save).

- Make new tunables a `var` (not `const`) on their script and add them to `tuning.cfg` with a short German `;` comment (meaning, unit).
- Bind each new section once in `konvoi.gd`: `live_tuning.bind("<section>", <object>)`; keys are property names.
- When an existing `const` turns out to be something worth tuning, move it into `tuning.cfg` too.
- F1-menu values that also live in `tuning.cfg` write back via `live_tuning.store()`, so the file stays the single source.
