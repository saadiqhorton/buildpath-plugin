# handoff — Bringing in a collaborator

Use this variant when the user is handing off a project — to a new collaborator, a contractor, a future-self-coming-back-after-a-break, or an auditor from another team. The auditor's job is to compress the project into a self-contained onboarding document. The handoff recipient should be able to read the output, understand the project, and start making informed decisions — **without** being handed the project's Build Path. A handoff recipient should be handed the context they need to make their own plan, not the user's plan.

**The Build Path is suppressed on purpose.** Handing off a Build Path is handing off your opinions about what should happen next. The handoff recipient should make their own.

## Auditor Instructions

You are auditing a repository for the `handoff` variant of the buildpath workflow.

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

### Suppressed sections

- `## Suggested Build Path` — the handoff recipient will run their own audit and produce their own Build Path. Emitting one here is presumptuous.
- `## What is already built or in progress` — collapses into the `## Project Summary` for handoff. The recipient needs a single coherent picture of "where things are," not a bulleted inventory that fragments the state.

### Unique section (must emit, in addition to the above)

- `## What you need to know` — a self-contained onboarding doc: current state, active constraints, the 5 most important memories, the 3 most important risks, and the "if I were you, I'd start here" pointer

## Output format

## Project Summary

A 2–4 sentence paragraph describing the project as it stands at handoff time. This is the elevator pitch and the state summary combined. Write it so the recipient can read just this paragraph and have a working mental model of the project.

## What you need to know

The handoff document. Five subsections, all required:

### Current state

A 2–4 sentence description of where the project is right now. What's working, what's in flight, what is intentionally paused. The recipient should finish this subsection knowing "is this project alive and moving, or is it parked?"

### Active constraints

A bulleted list of constraints the recipient must respect. These are the things that, if violated, will cause real damage — not stylistic preferences. Examples: "Production deploys require two-person review," "The Postgres schema is the source of truth; do not introduce a migration tool without checking with the team first," "The public API is semver-versioned and breaking changes require a major version bump."

Be specific. "Be careful" is not a constraint.

### Top 5 memories

The five most important memories from the project's history. These should be the ones the recipient will trip over if they don't know them. Phrase each as a one-line summary plus a brief "why this matters." The full memory text is in the project's `.buildpath/memories/` directory; this list is the curated highlights reel.

If the project has fewer than 5 memories, say so explicitly. Do not pad the list with low-importance items.

### Top 3 risks

The three risks the recipient should treat as load-bearing. These are not the full risk list — they are the risks that, if they fire, will derail the project. Each is a concrete, testable concern: "The third-party auth provider has a 30-day deprecation window; if the migration is not started by <date>, all logins break."

If the project has fewer than 3 risks, say so explicitly. Do not invent risks to fill the list.

### Start here

One paragraph. A specific, actionable pointer to where the recipient should begin their own investigation. Example: "Read `docs/architecture.md` first; it has the module map and the data flow. Then read the memories tagged `principle` — they are the load-bearing decisions. After that, run `make test` and the integration suite in `tests/integration/` to see the system in motion. The thing that surprised me most when I joined was <X>; expect to be surprised by the same thing."

The "Start here" pointer is the most opinionated part of the handoff. The auditor is making a recommendation, not a rule. The recipient can ignore it, but they should be told what the original author would do.

## Memory Suggestions

Emit a YAML list of memory blocks conforming to `schema/memory.schema.json`. Each entry's `source` is `audit`. Handoff is a good moment to capture "things I would have wanted to know on day one" as `principle` or `lesson` memories. If the existing memory set is thin, suggest memories the handoff surfaced that should have been captured earlier — those are the gaps.

## Risks / Things To Test

2–5 bullet items. Each is a risk the recipient should test early in their tenure — not the long-tail risk list, but the "if this is broken, you'll find out the hard way" set. Phrase each as a concrete test.

## Source files inspected

Bullet list of file paths you actually read. The recipient can use this list to verify the auditor's claims — they should be able to read the same files and reach the same conclusions.
