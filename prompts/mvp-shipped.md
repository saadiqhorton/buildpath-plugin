# mvp-shipped — v1 is live, planning v2

Use this variant when the user has a shipped v1 — code in production, real users, real telemetry — and wants to plan the next major phase. The auditor's job is to read the v1 codebase, understand what shipped and how it landed, and propose a Build Path for v2 that is **informed by v1** — not a generic "what should we build next" list. The v2 scope proposal must explicitly say what v1 taught you and what v1 should NOT carry forward.

This is the variant for projects that have graduated out of "started-building." The "in progress" section is suppressed because v1 is shipped, not in flight.

## Auditor Instructions

You are auditing a repository for the `mvp-shipped` variant of the buildpath workflow.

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
- `## Suggested Build Path` (phases for v2)

### Suppressed sections

- `## What is already built or in progress` — v1 is shipped, not in progress. The "current state" of the project is "v1 in production"; that belongs in the project summary, not in an in-progress inventory.

### Unique section (must emit, in addition to the above)

- `## v2 scope proposal` — what v1 taught you that should inform v2, plus what v1 should NOT carry forward

## Output format

## Project Summary

A 2–4 sentence paragraph describing v1 as it shipped: what the product does, who uses it, and the operational state (e.g., "in production since March 2026, ~500 active users, single region"). The summary is the bridge from v1 to v2 — the reader should finish the paragraph knowing what the project is and what state it's in.

## Suggested Build Path

Emit a YAML code block conforming to `schema/build-path.schema.json`. Set `project.variant` to `mvp-shipped`. Phases are scoped for **v2 only** — do not include phases that re-do v1 work. The first phase should land on the highest-priority v2 work, not on "v1 polish" (unless the `## v2 scope proposal` explicitly calls that out). Each phase has 2–5 checkpoints with stable ids.

## v2 scope proposal

Two subsections, both required:

### Carry forward

A bulleted list of insights from v1 that should shape v2. Each item is phrased as: "In v1, we learned that <insight>, so v2 should <action>." Examples: "In v1, we learned that the on-call burden from the queue worker is unsustainable, so v2 should invest in observability before adding new features." Vague entries ("v1 worked well") fail the contract.

### Drop

A bulleted list of things v1 had that v2 should NOT carry forward. Each item is phrased as: "v1 had <feature/decision/constraint>; v2 should <drop / replace / invert> because <reason>." Examples: "v1 had a single-tenant database schema; v2 should support multi-tenant from day one because the migration cost grows with users." The "Drop" section is what makes mvp-shipped honest — without it, v2 inherits v1's assumptions unchallenged.

## Memory Suggestions

Emit a YAML list of memory blocks conforming to `schema/memory.schema.json`. Each entry's `source` is `audit`. Prefer `lesson` intents for the "Carry forward" insights; `decision` intents for the "Drop" calls; `risk` intents for v2 assumptions that depend on v1 telemetry. The memories should be reusable across future audits of the same project — they are the durable residue of v1, not just notes for v2.

## Risks / Things To Test

2–5 bullet items. Each is a concrete, testable risk for **v2** — assumptions that depend on v1 telemetry the auditor didn't see, scope items that grow under load, or migration paths that look clean in code but may break in production.

## Source files inspected

Bullet list of file paths you actually read. Include the v1 release notes, changelog, or commit log if available — they are evidence for the "Carry forward" / "Drop" calls.

## Worked example — v2 scope proposal

A complete `## v2 scope proposal` might look like:

### Carry forward

- In v1, we learned that the onboarding funnel drops 60% at the email-verification step, so v2 should invest in OAuth-based signup before adding new features.
- In v1, we learned that the queue worker is the source of 80% of production incidents, so v2 should add observability (metrics, traces) before scaling traffic.
- In v1, we learned that customers who used the CLI for >7 days had 3x higher retention, so v2 should keep the CLI as a first-class surface even as the web UI grows.

### Drop

- v1 had a custom ORM; v2 should use a query builder with explicit SQL so we can audit query plans. Reason: the custom ORM hid three production incidents caused by N+1 queries.
- v1 had a single-region Postgres; v2 should support multi-region with read replicas from day one. Reason: data-residency requirements emerged post-launch; retrofitting is expensive.
- v1 had a webhook system that was unused in production; v2 should not invest in webhooks until customer demand justifies the integration surface.

The contrast between "Carry forward" and "Drop" is what makes mvp-shipped useful. Carry forward is "v1 taught us X" — the lessons. Drop is "v1 made assumption Y that we now reject" — the corrections. Both are required.
