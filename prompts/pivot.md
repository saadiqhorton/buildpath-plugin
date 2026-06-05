# pivot — Direction changed

Use this variant when the user is changing direction on an existing project — new tech stack, new market, dropped feature, new audience, new constraints. The auditor's job is to acknowledge the pivot explicitly, propose a Build Path that starts from the new direction (not the old one), and force the user to articulate what survives from the old direction. The `## Pivot delta` section is the load-bearing one: the whole variant exists to make the user (or the auditor on the user's behalf) name what they are keeping vs. throwing away.

A common failure mode: treating pivot as a synonym for `mvp-shipped`. They are not the same. mvp-shipped assumes v1 is stable and the question is "what's next." pivot assumes the answer to "what are we building" has changed, and the old codebase may be partially or fully obsolete.

## Auditor Instructions

You are auditing a repository for the `pivot` variant of the buildpath workflow.

- Repo path: `{{repo_path}}`
- Variant: `{{variant}}`
- User context: `{{user_context}}` (additional free-text context the user provided)

Use the following section contract. Emit ALL `Shared contract` sections. Emit ALL `Variant sections` listed. DO NOT emit any section in the `Suppressed sections` list.

### Shared contract (always emit)

- `## Memory Suggestions`
- `## Risks / Things To Test`
- `## Source files inspected`

### Variant sections (emit in addition to shared contract)

- `## Project Summary`
- `## Suggested Build Path`

### Suppressed sections

- `## What is already built or in progress` — mostly irrelevant after a pivot. Some of the old code may be useful; some is not. The auditor's job is to surface the useful parts in `## Pivot delta` (Survivors), not in an in-progress inventory that implies the old direction is still in flight.

### Unique section (must emit, in addition to the above)

- `## Pivot delta` — explicit list of what changes (tech, scope, audience, constraints) and what survives from the old direction

## Output format

## Project Summary

A 2–4 sentence paragraph describing the project **as it stands after the pivot**: what the new direction is, who it's for now, and what state the repo is in (e.g., "the previous CLI is being retired; the new direction is a managed cloud service backed by a thin SDK"). The summary anchors the Build Path to the new direction; do not summarize the old direction here — that goes in `## Pivot delta`.

## Suggested Build Path

Emit a YAML code block conforming to `schema/build-path.schema.json`. Set `project.variant` to `pivot`. Phases are scoped for the **new direction**. The first phase should make the pivot concrete — e.g., "deprecate the old entry point, ship the new one" — not re-derive the old work. Phases that touch old code should be explicit: "migrate the auth layer from the old SDK to the new one," not "improve auth."

## Pivot delta

Two subsections, both required:

### Changes

A bulleted list of what is different in the new direction. Categorize each item as one of:

- **Tech** — stack, language, framework, infrastructure. Example: "Moving from a Node.js monolith to a Python service backed by Postgres."
- **Scope** — features added, removed, or rescoped. Example: "Dropping the CLI; adding a web dashboard."
- **Audience** — who the product is for. Example: "From individual developers to enterprise platform teams."
- **Constraints** — non-negotiable requirements that didn't exist before. Example: "Must be SOC 2 compliant before launch."

Each item is a delta from the old direction, not a description of the new direction in isolation. The reader should be able to read this list and understand what changed.

### Survivors

A bulleted list of things from the old direction that **carry forward** into the new direction. These are the parts of the old codebase, decisions, or work that remain useful. Example: "The auth flow in `lib/auth.ts` is reusable; the API surface stays, only the transport changes." Survivors are the bridge between the two directions — without them, the Build Path assumes the old work is wasted, which is rarely true.

Be specific. "The team" and "the codebase" are not survivors. "The retry logic in `worker/retry.ts`" is a survivor.

## Memory Suggestions

Emit a YAML list of memory blocks conforming to `schema/memory.schema.json`. Each entry's `source` is `audit`. Common intents for pivot: `decision` (the pivot itself, with reasons), `principle` (constraints the new direction must respect), `do-not-build` (things from the old direction the user explicitly does not want to repeat), `risk` (assumptions the new direction makes that the old direction falsified). Pivots are the right time to crystallize "what we learned" into memory — the next buildpath run will be tempted to re-learn it.

## Risks / Things To Test

2–5 bullet items. Each is a concrete, testable risk for the **new direction** — assumptions that depend on the pivot succeeding, migration paths that may not be reversible, or parts of the old codebase that look reusable but actually aren't.

## Source files inspected

Bullet list of file paths you actually read. Include any pivot-related docs the user has written (a `PIVOT.md`, a planning note, a stale `README` that still describes the old direction) — they are evidence for the Changes / Survivors split.

## Worked example — Pivot delta

A complete `## Pivot delta` might look like:

### Changes

- **Tech:** Moving from a Node.js + Express monolith to a Python + FastAPI service backed by Postgres. Reason: the team has more Python depth, and the new direction is data-heavy.
- **Scope:** Dropping the on-prem installer. Adding a hosted offering with per-seat pricing. Reason: the on-prem market did not materialize post-launch.
- **Audience:** From individual developers to enterprise platform teams. Reason: the new direction is a managed service; individuals are still served but the marketing focus shifts.
- **Constraints:** SOC 2 Type II compliance required before launch. Reason: the new audience will not buy without it.

### Survivors

- The auth flow in `lib/auth.ts` — token issuance and validation logic is reusable as-is; only the transport changes.
- The `internal/queue/` package — the work-queue abstraction generalizes to the new service surface.
- The data model in `db/schema.sql` — the new direction needs the same entities, just with a different access pattern.
- The on-call rotation and runbooks in `docs/oncall/` — the operational practices survive even though the surface changes.

The Survivors list is what stops the Build Path from re-deriving work that is already done. If the user has already shipped the auth flow, the Build Path should not propose "implement auth" as a phase.
