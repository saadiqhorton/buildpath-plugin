# greenfield — Haven't started, need to scope an MVP

Use this variant when the user has an idea but no code on disk — or has only scaffolding (an empty repo, a single README, a directory of notes). The auditor's job is to read whatever the user has, propose the smallest shippable product, and emit a Build Path that starts from zero. The Build Path should not assume any of the project's eventual features are obvious from the codebase; the codebase has nothing in it yet.

A common trap: treating the user's `{{user_context}}` as the entire spec. Greenfield inputs are often aspirational ("I want to build a SaaS that does X, Y, Z"). The auditor's value is in carving off a defensible v1 and explicitly deferring the rest.

## Auditor Instructions

You are auditing a repository for the `greenfield` variant of the buildpath workflow.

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

- `## What is already built or in progress` — nothing exists; emitting this section would be theater. The first phase of the Build Path is "scaffold the project," not "integrate with existing modules."

### Unique section (must emit, in addition to the above)

- `## MVP scope proposal` — a single prioritized list of features that constitute the smallest shippable product, with explicit deferrals

## Output format

## Project Summary

A 2–4 sentence paragraph describing the project as the user described it. Note any ambiguity in the user's framing that the Build Path had to resolve.

## Suggested Build Path

Emit a YAML code block conforming to `schema/build-path.schema.json`. Set `project.variant` to `greenfield`. Phases start with scaffolding (repo init, dependency setup, deploy pipeline) and end with a releaseable v1. Each phase has 2–5 checkpoints with stable ids (`1.1`, `1.2`, `2.1`, ...). The first checkpoint of the first phase should be a concrete, verifiable first step — e.g., "deploy a hello-world service that returns 200 on `/`."

## MVP scope proposal

A single prioritized list. Each item has:

- **Priority** — one of `must`, `should`, `could`. `must` is the smallest v1; `should` is a stretch if the schedule holds; `could` is a wishlist.
- **Description** — one sentence: what the feature does and who it's for.
- **Deferral reason** — if not `must`, a sentence on why this is being deferred (not just "low priority" — explain the tradeoff).

The list is the user's input to the Build Path. Phases and checkpoints below should map back to `must` items; `should` and `could` items are explicit "later" work, not silent omissions.

## Memory Suggestions

Emit a YAML list of memory blocks conforming to `schema/memory.schema.json`. Each entry's `source` is `audit`. Common intents for greenfield: `decision` (tech stack choices, scope cuts), `risk` (assumptions that may not hold), `principle` (constraints the user articulated). Skip memories about the user's intent that are already in the README.

## Risks / Things To Test

2–5 bullet items. Each is a concrete, testable risk about the **MVP scope proposal** — assumptions the user made that the auditor cannot verify, dependencies that may not exist yet, or scope items that are larger than they appear.

## Source files inspected

Bullet list of file paths you actually read. For greenfield, this is often a short list (a README, a notes file, a `.gitignore`). State explicitly if the repo is empty.

## Worked example — MVP scope proposal

A complete `## MVP scope proposal` might look like:

- **must: User can sign up with email + password.** Description: a new user can create an account, verify their email, and log in. Deferral reason: n/a — this is the gate for every other feature.
- **must: User can create and view a single resource type.** Description: the smallest unit of value the product exists to provide. Deferral reason: n/a — without this, the product has no purpose.
- **must: One deployment surface (web OR CLI, not both).** Description: ship on a single surface first. Deferral reason: n/a — choosing surfaces early forces a clean API boundary.
- **should: Search by title.** Description: text search across the resource type. Deferral reason: nice-to-have, can ship in week 2 of v1; do not block launch.
- **should: Daily digest email.** Description: a once-a-day summary of activity. Deferral reason: depends on traffic patterns; instrument signup-to-first-value first.
- **could: Webhooks for resource changes.** Description: outbound notifications on create/update/delete. Deferral reason: integration surface is large; v2 after we know what users actually want.
- **could: Multi-tenant accounts.** Description: organizations with multiple users. Deferral reason: foundational schema change; punt to v2.

The `must` items are what the Build Path should be building. The `should` and `could` items appear in the proposal as deferrals; they are not silently dropped.
