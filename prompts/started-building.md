# started-building — Existing project, partial state

Use this variant when the user has a repository that already has code on disk and has been working on it for a while. The project is mid-flight: some features are built, some are in progress, some are not started. The auditor's job is to take a snapshot of the current state, identify what's done and what's not, preserve the load-bearing decisions already made, and propose a Build Path that resumes work from where things actually are — not from a greenfield starting point.

This is the variant the system proved against ResQ. It is the most general "audit an existing repo" case and should be the default if the user is unsure which variant to pick.

## Auditor Instructions

You are auditing a repository for the `started-building` variant of the buildpath workflow.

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
- `## What is already built or in progress`
- `## Decisions and dependencies to preserve`
- `## Suggested Build Path` (with phases + checkpoints)

### Suppressed sections

None from the shared set. Emit everything in the shared contract.

### Unique section (must emit, in addition to the above)

- `## What is complete vs. still needed for v1` — explicit gap analysis between current state and shippable v1

## Output format

## Project Summary

A 2–4 sentence paragraph describing what this project is, who it's for, and the current trajectory. Write it as if explaining the project to a smart new collaborator who has not seen the repo.

## What is already built or in progress

A bulleted inventory. For each major area, note: what exists on disk, what's a stub, what's in flight. Group by feature area or module, not by file path. Reference specific files in the inventory so the reviewer can verify.

## Decisions and dependencies to preserve

A list of decisions already baked into the codebase that constrain the Build Path. Includes: chosen tech stack, third-party dependencies, schema choices, deployment assumptions, and any "do not change" architectural calls. Each item should explain WHY the decision was made (or why it should be preserved) — not just state what it is.

## Suggested Build Path

Emit a YAML code block conforming to `schema/build-path.schema.json`. Set `project.variant` to `started-building`. Phases should resume from the current state — the first phase should describe the next concrete piece of work, not re-litigate completed work. Each phase has 2–5 checkpoints, each with a unique `id` like `1.1`, `1.2`, `2.1`. The `current` pointer should land on the first checkpoint of the first non-complete phase.

## What is complete vs. still needed for v1

Use a markdown table with three columns: **What**, **Status** (one of `complete` / `in-progress` / `blocked` / `not-started`), **Notes**. Every row is a discrete unit of v1 scope — a feature, a piece of infrastructure, or a release gate. The table is the gap analysis: the user should be able to read it and see, at a glance, how far the project is from a shippable v1.

## Memory Suggestions

Emit a YAML list of memory blocks conforming to `schema/memory.schema.json`. Each entry's `source` is `audit`. Prefer `principle` and `decision` intents for architectural calls you found in the code; `risk` for things that look fragile; `lesson` for patterns that worked well. Skip memories that are obvious from reading the README.

## Risks / Things To Test

2–5 bullet items. Each is a concrete, testable risk. Examples of the right shape: "If the database is wiped, the migration order depends on a side-effect in `seed.ts` — verify the order is documented." Examples of the wrong shape: "Code quality could be improved." Reject the latter.

## Source files inspected

Bullet list of file paths you actually read. Paths relative to `{{repo_path}}`. The reviewer uses this list to weigh whether your claims are grounded in evidence.

## Worked example — gap analysis table

A complete `## What is complete vs. still needed for v1` table might look like:

| What | Status | Notes |
|------|--------|-------|
| Auth: signup + login | complete | `src/auth/`, `tests/auth.test.ts` — covers email/password; OAuth deferred |
| Auth: password reset | in-progress | `src/auth/reset.ts` exists, missing email-send integration |
| Database migrations | complete | All v1 migrations applied; see `db/migrations/` |
| Public REST API | not-started | Spec exists in `docs/api.md`; no implementation |
| CI pipeline | blocked | Waiting on secrets from infra team; tracked in INFRA-47 |
| Deploy to staging | not-started | Phase 2 of Build Path |
| Production monitoring | not-started | Phase 3 of Build Path |

The table is meant to be scannable. The reviewer should be able to count the `complete` rows and report "v1 is 3/7 done" without reading the rest of the audit.
