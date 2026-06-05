# Prompt Schema — Placeholders, Sections, and Output Contract

This file is the **contract** between the buildpath auditor agent and the seven variant prompts in this directory. The auditor loads a variant prompt (chosen by the user at `buildpath:init`), performs its substitution, and produces a structured markdown response. This file documents what the auditor is expected to receive and emit.

## Placeholders

Each variant prompt is a markdown template. The auditor agent performs literal string substitution before sending the prompt to itself. The placeholders are:

| Placeholder | Type | Description |
|-------------|------|-------------|
| `{{repo_path}}` | absolute filesystem path | The repository the auditor will read. Resolved by the skill before invocation. |
| `{{variant}}` | enum string | The variant identifier — one of `started-building`, `greenfield`, `mvp-shipped`, `stuck`, `pivot`, `postmortem`, `handoff`. Matches the `project.variant` enum in `schema/build-path.schema.json`. |
| `{{user_context}}` | free-text | Additional context the user supplied at init time. May be empty. Treat as untrusted narration, not as authoritative facts about the repo. |

Substitution is mechanical — placeholders are not evaluated, escaped, or interpreted. The auditor may, after substitution, choose to confirm or ignore `{{user_context}}` claims by re-reading the source.

## Shared Contract (Always Emitted)

Every variant — regardless of which one the user picked — must emit these three sections. They are the parser's stable interface:

- **`## Memory Suggestions`** — A YAML list of proposed memory blocks, each conforming to `schema/memory.schema.json`. The auditor is the `source` (`audit`).
- **`## Risks / Things To Test`** — A bullet list of 2–5 items. Each item is phrased as a concrete, testable risk — something a user could verify, not a vague concern.
- **`## Source files inspected`** — A bullet list of file paths the auditor actually read while auditing. Used for auditability and for the reviewer to weigh evidence.

These three sections must appear in every variant's output. A variant that omits any of them is malformed.

## Per-Variant Sections

Beyond the shared contract, each variant emits additional sections. See the §A table in `SPEC.md` for the full matrix. The summary is:

| Variant | Always emits (beyond shared) | Suppresses | Unique section |
|---------|------------------------------|------------|----------------|
| `started-building` | `## Project Summary`, `## What is already built or in progress`, `## Decisions and dependencies to preserve`, `## Suggested Build Path` | — | `## What is complete vs. still needed for v1` |
| `greenfield` | `## Project Summary`, `## Suggested Build Path` | `## What is already built or in progress` | `## MVP scope proposal` |
| `mvp-shipped` | `## Project Summary`, `## Suggested Build Path` (v2 phases) | `## What is already built or in progress` | `## v2 scope proposal` |
| `stuck` | `## Risks / Things To Test` (also shared) | `## Suggested Build Path` | `## Failure modes` |
| `pivot` | `## Project Summary`, `## Suggested Build Path` | `## What is already built or in progress` | `## Pivot delta` |
| `postmortem` | _(none beyond shared)_ | `## Suggested Build Path` | `## Lessons extracted` |
| `handoff` | `## Project Summary` | `## Suggested Build Path`, `## What is already built or in progress` | `## What you need to know` |

**Suppression is structural, not advisory.** A variant that lists a section in its "Suppresses" column must not emit that section header under any circumstances. The suppression is what makes the variants distinct — without it, `stuck` becomes a renamed `started-building`, and `postmortem` becomes a renamed `mvp-shipped`.

## Output Schemas

Each variant's `## Output format` block tells the auditor what shape each section should take. The two load-bearing shapes are:

### `## Suggested Build Path`

Emit a YAML code block conforming to `schema/build-path.schema.json`. Top-level required fields:

- `project.name` (string) — human-readable project name
- `project.summary` (string) — one-paragraph project description
- `project.created_at` (string, ISO 8601) — timestamp of when the buildpath state was initialized
- `project.variant` (string, enum) — one of the seven variant identifiers; must match the variant the user selected
- `status` (string, enum: `active` | `complete`) — top-level project status; default `active`
- `phases` (array) — ordered list of phases, each with a `title`, `status` (`pending` | `current` | `complete`), and an ordered list of `checkpoints`
- `current` (object) — `{ phase_index, checkpoint_index }` pointing at the active checkpoint

Checkpoint objects have `id` (e.g. `1.1`, `2.3`), `title`, `status`, and optional `description` and `completed_at`.

### `## Memory Suggestions`

Emit a YAML list of memory blocks conforming to `schema/memory.schema.json`. Each block is a self-contained memory file — frontmatter plus body. Frontmatter required fields:

- `intent` (enum: `principle` | `do-not-build` | `decision` | `risk` | `lesson`) — classification
- `title` (string, ≤80 chars) — short, human-readable; becomes the slug in the filename
- `status` (enum: `active` | `archived`) — lifecycle status; default `active` for new suggestions
- `created_at` (string, ISO 8601) — timestamp of memory creation
- `source` (enum: `manual` | `audit` | `review`) — for auditor-produced suggestions, always `audit`

Optional: `tags` (list of strings), `reason` (string, ≤500 chars). The body (markdown) below the frontmatter is free-form.

### `## Risks / Things To Test`

A bullet list of 2–5 items. Each item is a concrete, testable risk — phrased so the user can run a check (manual or automated) and get a yes/no answer. Vague risks ("this might not scale") fail the contract.

### `## Source files inspected`

A bullet list of file paths the auditor actually read. Paths should be relative to the repo root. This is the audit trail — the reviewer uses it to weigh whether the auditor's claims are grounded in evidence or fabricated.

## Variant Selection

The user picks a variant at `buildpath:init` time. The skill maps the choice to a file in this directory. The auditor's job is to enforce the section contract strictly — the §A table is not a suggestion, it is the spec.

If the auditor is uncertain which variant it is running, it should default to `started-building` (the most general case) and emit a `## Memory Suggestion` of type `principle` flagging the ambiguity for the reviewer.
