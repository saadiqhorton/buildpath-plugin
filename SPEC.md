# `buildpath` — Claude Code Plugin Specification

**Status:** Design complete. Ready for implementation.
**Target:** Claude Code v2.x plugin system
**License:** MIT
**Repo:** `~/projects/buildpath-plugin/`

---

## How to read this spec

If you're implementing this plugin, read in this order:

1. **§A — Required Output Sections** (this is the load-bearing table that defines what each variant actually produces. If you skip it, you'll write `stuck.md` as a renamed `started-building.md`.)
2. **§4.4 — Variant Prompts** (the seven variant files in `prompts/`)
3. **§4.2 — Agents** (the four plugin agents in `agents/`, their frontmatter is the actual policy)
4. Everything else (skills, schemas, hooks, scripts, state format) follows from the above.

§1–§3 set the context. §4 is the spec. §5–§7 are the contract. §8–§12 are the boundaries.

---

## 1. Overview

`buildpath` is a Claude Code plugin that implements a guided AI build workflow with persistent project memory. It turns any local repository into a structured project with phases, checkpoints, and durable decision memory — replicating the core loop of the AIAnchor SaaS (aianchor.dev, $10/mo) without the web UI, the subscription, or the vendor lock-in.

**The core insight:** AIAnchor's value is mechanical, not magical. It is (1) a prompt template, (2) stateful project tracking, (3) a human-in-the-loop review inbox. A Claude Code plugin can deliver all three with the LLM call itself remaining in the user's existing AI tool of choice (Claude Code, Cursor, Codex, ChatGPT, local Ollama, etc.).

**The differentiator over the SaaS version:** the audit agent's read-only constraint is enforced at the runtime level via `disallowedTools: Write, Edit, NotebookEdit` in the plugin-agent's frontmatter. The SaaS version's "do not modify any files" is a *request* to the LLM. The plugin makes it a *policy the runtime enforces*.

---

## 2. Goals & Non-Goals

### Goals

- Replace the $10/mo AIAnchor subscription for solo local-first use
- Keep all project state in the repo as git-trackable YAML + markdown
- Work with any AI tool the user already pays for (no LLM call inside the plugin)
- Enforce read-only at the runtime level for any code that audits a repo
- Cover the full project lifecycle with variant prompts (not just "started building")
- Generate deterministic CLAUDE.md exports that compose with existing Claude Code setups
- Be installable from a single git URL with `/plugin install`

### Non-Goals

- Web UI, dashboard, browser-based review
- Multi-device sync (git is the sync layer; the act of reviewing requires Claude Code)
- Team collaboration features (repo is git-shareable, loop is solo)
- AI Tool Bridge (external AI tools POSTing suggestions to an inbox)
- Memory grading, scoring, or quality metrics
- Replacing the user's choice of AI tool — the plugin is tool-agnostic by design

---

## 3. Architecture

### 3.1 The Loop

```
init → checkpoint → run (in any AI tool) → review → advance
  ↑                                                    |
  └──────────────── reset / archive ───────────────────┘
```

- **init** — runs the auditor agent against the repo, scaffolds `.buildpath/`, generates Build Path YAML + memory suggestions
- **checkpoint** — reads the current checkpoint from `build-path.yaml`, generates a focused prompt combining checkpoint text + active memories + guardrails
- **run** — user pastes the prompt into any AI tool, gets a response back
- **review** — user pastes the response back, the reviewer agent parses it into proposals queued in `inbox.md` for human approval
- **advance** — human-approved items move from `inbox.md` to `memories/`, current checkpoint marked complete, pointer advances

### 3.2 Plugin Components

Per the Claude Code plugin schema (code.claude.com/docs/en/plugins-reference), the plugin uses:

- **Skills** (`skills/<name>/SKILL.md`) — orchestrators. Invoke agents, read/write `.buildpath/`, ask user questions. Five skills total.
- **Agents** (`agents/<name>.md`) — focused workers. Frontmatter enforces policy (tools, turns, isolation). Body is the prompt. Four agents total.
- **Prompts** (`prompts/<variant>.md`) — variant audit prompt templates. The auditor agent loads the right one based on the user's choice at init. Seven variants.
- **Hooks** (`hooks/hooks.json`) — `PreToolUse` on Bash to block a narrow set of destructive patterns during audit phases. One hook.
- **Schemas** (`schema/`) — top-level cluster. JSON Schemas for the `.buildpath/` state files. Three schemas + examples.
- **Scripts** (`scripts/`) — shell scripts called by hooks or skills. Three scripts.

### 3.3 Agent → Skill Handoff

Skills delegate to plugin agents rather than doing work inline. The agent's frontmatter (disallowedTools, maxTurns, isolation) is the actual policy; the skill body just orchestrates.

This means the read-only guarantee on the auditor is enforced by the Claude Code runtime, not by the LLM following a prompt. Same for max turn limits and worktree isolation.

For agents that only need to read state and emit text (checkpoint-runner, exporter), the disallowedTools list is empty — they have read access to `.buildpath/` and `Bash` to read other files, but don't need Write.

---

## 4. Plugin Components — Detailed

### 4.1 Manifest

**File:** `.claude-plugin/plugin.json`

```json
{
  "name": "buildpath",
  "description": "Guided AI build workflow with persistent project memory. Replicates the AIAnchor Build Path loop locally as a Claude Code plugin.",
  "version": "0.1.0",
  "author": {
    "name": "Saadiq Horton"
  },
  "homepage": "https://github.com/saadiqhorton/buildpath-plugin"
}
```

**Naming rules followed:**
- The only file inside `.claude-plugin/` is `plugin.json`
- All other directories are at the plugin root
- Skill namespace prefix: `/buildpath:` (e.g., `/buildpath:init`)

### 4.2 Agents

All four agents live in `agents/` as markdown files with YAML frontmatter. Frontmatter is the policy layer; body is the prompt.

#### 4.2.1 `buildpath-auditor`

**File:** `agents/buildpath-auditor.md`

**Frontmatter:**
```yaml
---
name: buildpath-auditor
description: Audits a repository and generates a Build Path + memory suggestions. Use when initializing or re-deriving a buildpath workflow.
model: opus
effort: high
maxTurns: 30
disallowedTools: Write, Edit, NotebookEdit
isolation: worktree
---
```

**Body:** Instructions to:
1. Read `prompts/<variant>.md` based on user choice
2. Use the variant's placeholders + the project context to construct the final audit prompt
3. Scan the repo structure, read key files, identify decisions, dependencies, guardrails
4. Emit the Build Path in the YAML format defined by `schema/build-path.schema.json`
5. Emit memory block suggestions in the format defined by `schema/memory.schema.json`
6. Return both as structured output (no auto-write — init skill applies them after human review)

**Why `disallowedTools: Write, Edit, NotebookEdit`:** The auditor is a *proposer*, not an *applier*. The init skill takes the auditor's output and asks the user to approve before writing `.buildpath/`. This is the human-in-the-loop gate that preserves the AIAnchor pattern.

**Why `isolation: worktree`:** The auditor gets a clean snapshot of HEAD. Uncommitted user changes don't pollute the audit. The worktree is automatic, the user doesn't manage it.

**Worktree isolation fallback:** include this in the auditor's body, not just the spec:

> If the Claude Code runtime does not support `isolation: worktree` for plugin agents (some versions or configurations strip it), fall back to reading from the current working directory. In that case, the audit may see uncommitted changes. The init skill should warn the user: "Worktree isolation unavailable — auditing the working tree as-is, including any uncommitted changes." Document the fallback in the agent body so the failure mode is owned by the plugin, not left to spec reading.

**Why `model: opus`:** The audit is a synthesis job over a real codebase. Quality matters more than cost.

**Why `maxTurns: 30`:** Enough to map a real repo. Beyond 30 turns, the audit is going in circles — user should switch to the `stuck` variant.

#### 4.2.2 `buildpath-checkpoint-runner`

**File:** `agents/buildpath-checkpoint-runner.md`

**Frontmatter:**
```yaml
---
name: buildpath-checkpoint-runner
description: Generates the focused prompt for the current checkpoint by combining checkpoint text, active memories, and guardrails.
model: sonnet
effort: medium
maxTurns: 10
---
```

**Body:** Instructions to:
1. Read `.buildpath/build-path.yaml`, find the current phase + checkpoint
2. Read all active memories from `.buildpath/memories/`
3. Compose a focused prompt: current checkpoint text first, then "What AI must know" (active memories), then "What AI must not change" (do-not-build / principle memories)
4. Emit the prompt as a code block, ready for the user to copy

**Why no `disallowedTools`:** This agent only reads `.buildpath/` and emits text. The skill (`checkpoint/SKILL.md`) is what advances the pointer via Write — the agent doesn't.

**Why `sonnet` instead of `opus`:** Templating, not synthesis. Sonnet is fast and cheap for this.

#### 4.2.3 `buildpath-reviewer`

**File:** `agents/buildpath-reviewer.md`

**Frontmatter:**
```yaml
---
name: buildpath-reviewer
description: Parses a pasted AI response into structured proposals for memory additions, risk items, and Build Path updates. Never auto-applies.
model: sonnet
effort: medium
maxTurns: 15
disallowedTools: Write, Edit, NotebookEdit
---
```

**Body:** Instructions to:
1. Read the current `.buildpath/build-path.yaml` to understand context
2. Parse the pasted response for:
   - Memory block suggestions (principle / do-not-build / decision / risk)
   - Risk items (things to test or verify)
   - Checkpoint completion signals ("done", "completed", "shipped")
   - Build Path update proposals (new checkpoints, phase re-ordering)
3. Emit each proposal in the schema-defined format
4. Do **not** apply anything — the review skill queues proposals in `inbox.md` for human approval

**Why `disallowedTools` here too:** Review = propose. The skill that handles the user's approval/rejection is what writes to state.

#### 4.2.4 `buildpath-context-exporter`

**File:** `agents/buildpath-context-exporter.md`

**Frontmatter:**
```yaml
---
name: buildpath-context-exporter
description: Generates a deterministic CLAUDE.md from the current Build Path state. Reproducible byte-for-byte from .buildpath/ files.
model: haiku
effort: low
maxTurns: 5
---
```

**Body:** Instructions to:
1. Read `.buildpath/build-path.yaml` + all active memories
2. Emit CLAUDE.md in the deterministic format:
   - `# Build Path: <project-name>` (or `# Build Path: <project-name> — COMPLETE (last completed: <date>)` if `status: complete`)
   - `## Current focus: <phase> → <checkpoint>`
   - `## Active memories: <list with Intent / Title>`
   - `## Do not change: <list of principle / do-not-build memories>`
3. Include a header comment marking the export as deterministic and pointing to `.buildpath/` as the source of truth

**Why `haiku`:** This is templating from structured input. No synthesis needed.

**Why "deterministic" is a real property, not marketing:** Same `.buildpath/` state → same CLAUDE.md output. No LLM judgment in the export path. The export agent is just a YAML-to-markdown converter with formatting.

### 4.3 Skills

Five skills, each in `skills/<name>/SKILL.md` with optional `references/` subdirectory.

#### 4.3.1 `init`

**Files:** `skills/init/SKILL.md`, `skills/init/references/variant-picker.md`

**Trigger:** User types `/buildpath:init` in a repo that doesn't have `.buildpath/` yet (or wants to re-derive it).

**Flow:**
1. Check if `.buildpath/` exists. If yes, ask user: re-derive (full re-audit) or archive and restart?
2. Ask the user which variant matches their project state (load `references/variant-picker.md` for the 4-question picker)
3. Invoke `@buildpath-auditor` with the chosen variant
4. Take the auditor's structured output, present it to the user in a readable summary
5. On user approval, write `.buildpath/build-path.yaml` + initial memory files
6. Run `scripts/validate-state.sh` to confirm schema compliance
7. Print next steps (suggest `/buildpath:checkpoint` to start working)

**Reference file** (`references/variant-picker.md`): the 4 questions that pick a variant. See §4.4 for the variant list and §A for what each variant produces.

#### 4.3.2 `checkpoint`

**File:** `skills/checkpoint/SKILL.md`

**Trigger:** User types `/buildpath:checkpoint` to get the focused prompt for the current checkpoint.

**Flow:**
1. Verify `.buildpath/build-path.yaml` exists; if not, redirect to `/buildpath:init`
2. Invoke `@buildpath-checkpoint-runner`
3. Print the generated prompt in a code block the user can copy
4. Suggest: paste into your AI tool of choice, then run `/buildpath:review` when you have a response

**Argument:** Optional `$ARGUMENTS` to specify a different checkpoint than the current one (e.g., `/buildpath:checkpoint 2.3` to skip ahead).

**Edge cases:**
- `$ARGUMENTS` references a checkpoint that doesn't exist → error, list available checkpoints
- `$ARGUMENTS` references a checkpoint already marked `complete` → confirm with user, show what's there
- `$ARGUMENTS` references a checkpoint in a previous phase → confirm with user (skipping backward is unusual)

#### 4.3.3 `review`

**File:** `skills/review/SKILL.md`

**Trigger:** User types `/buildpath:review` followed by a pasted AI response (via `$ARGUMENTS` or via paste).

**Flow:**
1. Verify `.buildpath/build-path.yaml` exists
2. Invoke `@buildpath-reviewer` with the pasted response
3. Take the reviewer's proposals, write them as a new section in `.buildpath/inbox.md` with a timestamp + source checkpoint reference
4. Present each proposal to the user one at a time: approve, edit, or reject
5. Approved items get written to `memories/`; rejected items get marked `[rejected]` in `inbox.md`; edited items get written with the user's modifications

**The human-in-the-loop gate is the whole point of this skill.** Nothing auto-saves.

#### 4.3.4 `export`

**File:** `skills/export/SKILL.md`

**Trigger:** User types `/buildpath:export` to refresh the project's CLAUDE.md.

**Flow:**
1. Verify `.buildpath/build-path.yaml` exists
2. Invoke `@buildpath-context-exporter`
3. Write the output to `./CLAUDE.md` (overwriting the previous export)
4. Run `scripts/export-context.sh` as a sanity check (it should reproduce the same output if the state hasn't changed)
5. Print a diff summary if the export changed

**Why this is useful:** CLAUDE.md in every project root means Claude Code (and any other AI tool that reads CLAUDE.md) gets the current Build Path state automatically. No manual context-setting per session.

#### 4.3.5 `advance`

**File:** `skills/advance/SKILL.md`

**Trigger:** User types `/buildpath:advance` to mark the current checkpoint complete and move to the next.

**Flow:**
1. Verify `.buildpath/build-path.yaml` exists and there's a current checkpoint
2. Show the current checkpoint, ask the user to confirm it's actually done (not just "I want to move on")
3. If confirmed:
   - Mark the checkpoint `status: complete` in `build-path.yaml` (set `completed_at` timestamp)
   - Advance the current pointer to the next incomplete checkpoint
   - If the current phase is fully complete, advance to the next phase
4. **Terminal state:** if the user just completed the last checkpoint in the last phase, flip top-level `status: active` → `complete`, set `project.completed_at` timestamp, and inform the user the project is done. The loop doesn't end — `/buildpath:init` archives the current `.buildpath/` to `.buildpath-archive-<date>/` and starts fresh for the next version.
5. Run `scripts/validate-state.sh`
6. Print the new current checkpoint, suggest `/buildpath:checkpoint` to start it

**Edge case:** User says "I want to skip this checkpoint entirely" (decided it's not needed). Skill asks for a reason, logs it as a memory suggestion, advances.

**SKILL.md body structure (all five skills):** Each skill's `SKILL.md` should follow the GSD pattern for auditability and lazy loading of reference content. The top of each file is YAML frontmatter, then a `<objective>` block, then an `<execution_context>` block:

```yaml
---
name: buildpath:init
description: Initialize a buildpath workflow in the current repo. Scaffolds .buildpath/ from a variant audit.
allowed-tools: [Read, Bash, Task, AskUserQuestion]   # additive allowlist only (see note below)
requires: []                                          # self-documentation; runtime does not enforce
---
```

**`allowed-tools` is an additive allowlist, not a safety boundary.** Per the official Claude Code skill semantics and confirmed by GitHub issue #37683 (closed as not planned, May 2026), the field auto-approves the listed tools without per-use prompts — it does NOT block other tools. The real tool restriction in buildpath is the agent's `disallowedTools` (e.g., the auditor's `disallowedTools: Write, Edit, NotebookEdit`). Do not treat the skill's `allowed-tools` as a guarantee. A contributor who reads the list and assumes it's enforced will be wrong.

**`requires` is self-documentation, not a runtime constraint.** `requires` is a GSD convention that does not appear in the official Claude Code agent frontmatter field list. The runtime does not parse or enforce it. The actual prerequisite check is the skill body redirecting to the prerequisite skill (e.g., `/buildpath:checkpoint` before `/buildpath:init` → "Run /buildpath:init first to scaffold .buildpath/"). The `requires` field is kept in the spec for self-documentation; behavior is enforced in the skill body.

**`Task` (not `Agent`) is the subagent-spawning tool.** When the skill body says "spawn the @buildpath-auditor subagent," the underlying tool name is `Task`. The `Agent` token that appears in some skill frontmatter (including GSD's) is loose naming; the canonical tool is `Task`. The init skill's `allowed-tools` list reflects the correct tool name.

```markdown
<objective>
Initialize a buildpath workflow by running the auditor agent against the current
repo and scaffolding `.buildpath/` from the result, after human approval.

**Creates:**
- `.buildpath/build-path.yaml` — phases + checkpoints + current pointer
- `.buildpath/memories/<NNN>-<slug>.md` — initial memory blocks (one file per memory)
- `.buildpath/inbox.md` — empty inbox with header
</objective>

<execution_context>
@~/.claude/plugins/buildpath/skills/init/references/variant-picker.md
@~/.claude/plugins/buildpath/agents/buildpath-auditor.md
</execution_context>
```

The `<objective>` block lists artifacts the skill creates — makes the plugin auditable at a glance. The `<execution_context>` block uses `@`-references to pull in heavy reference content (variant picker, agent definitions) without inlining it. This is the GSD pattern and it's the right shape for buildpath.

**`requires:` frontmatter (self-documentation, not enforced):**

| Skill | `requires:` | Actual behavior on unmet prereq |
|-------|-------------|----------------------------------|
| `init` | _(none — entry point)_ | n/a |
| `checkpoint` | `[init]` | Skill body prints: "Run /buildpath:init first to scaffold .buildpath/" |
| `review` | `[init]` | Same |
| `export` | `[init]` | Same |
| `advance` | `[init]` | Same |

The runtime does not parse `requires:`. The skill body is what enforces the redirect.

### 4.4 Variant Prompts

Seven prompt files in `prompts/`, each a markdown template the auditor agent loads based on user choice at init time. Plus `_schema.md` documenting the placeholders and expected response sections.

**File:** `prompts/_schema.md`

Documents:
- The placeholder contract: `{{repo_path}}`, `{{variant}}`, `{{user_context}}` (free-text)
- The expected response sections every variant must produce (so the reviewer agent can parse consistently)
- The "always-emit" sections (Build Path YAML, memory suggestions) vs variant-specific sections

**Variants:**

1. **`started-building.md`** — existing project, partial state. The variant we already proved against ResQ.
2. **`greenfield.md`** — haven't started, need to scope an MVP.
3. **`mvp-shipped.md`** — v1 is live, planning v2 / next major phase.
4. **`stuck.md`** — checkpoint isn't moving, AI keeps going in circles. Forces a hard re-audit with fresh eyes.
5. **`pivot.md`** — direction changed (new tech, new market, dropped feature). Full re-derive, not just advance.
6. **`postmortem.md`** — v1 shipped, user wants to extract lessons into memories before planning v2.
7. **`handoff.md`** — bringing in a collaborator / handing off. Produces a "what you need to know" document, not a Build Path per se.

See **§A — Required Output Sections** for the exact structural differences between these variants. The §A table is what makes them real, distinct prompts rather than seven files with similar text.

**Why markdown, not code:** the prompt is content, not logic. Iterating on prompt wording is a content edit, not a code change. Keeping prompts as `.md` means they're diff-friendly and forkable.

**Iteration order:** write `started-building.md` first, wire it through the auditor, run against a real repo (ResQ is the test fixture), see what breaks, then write the other six. File dependencies say write all seven at once; iteration order says one at a time. The iteration order wins because the §A table is only load-bearing once you've seen real output of one variant and know whether the contract actually produces distinct outputs.

### 4.5 Schema Cluster

Top-level directory. Three JSON Schema files plus an `examples/` subdirectory.

**File:** `schema/build-path.schema.json`

Defines the structure of `.buildpath/build-path.yaml`:
- `project.name` (string, required)
- `project.summary` (string, required)
- `project.created_at` (ISO 8601 timestamp, required)
- `project.completed_at` (ISO 8601 timestamp, optional — set when top-level status flips to `complete`)
- `project.variant` (enum: one of the 7 variant names, required)
- `status` (enum: `active` | `complete`, required, default `active` — top-level project status)
- `phases` (array of phase objects, required)
  - `phase.title` (string, required)
  - `phase.description` (string, optional)
  - `phase.status` (enum: `pending` | `current` | `complete`, required)
  - `phase.checkpoints` (array of checkpoint objects, required)
    - `checkpoint.id` (string, required, unique within project — e.g., `"2.3"`)
    - `checkpoint.title` (string, required)
    - `checkpoint.description` (string, optional)
    - `checkpoint.status` (enum: `pending` | `current` | `complete`, required)
    - `checkpoint.completed_at` (ISO 8601 timestamp, optional)
- `current.phase_index` (integer, required)
- `current.checkpoint_index` (integer, required)

**File:** `schema/memory.schema.json`

Defines the structure of a single memory block (one per file in `.buildpath/memories/`):
- `intent` (enum: `principle` | `do-not-build` | `decision` | `risk` | `lesson`, required)
- `title` (string, required, max 80 chars)
- `details` (string, required, max 2000 chars)
- `tags` (array of strings, optional)
- `status` (enum: `active` | `archived`, required, default `active`)
- `created_at` (ISO 8601 timestamp, required)
- `source` (enum: `manual` | `audit` | `review`, required)
- `reason` (string, optional, max 500 chars — why this memory exists)

**File:** `schema/inbox.schema.json`

Defines the structure of `.buildpath/inbox.md` (a markdown file with a structured header):
- Top-level: markdown file with H1 title (`# BuildPath Inbox — <project name>`)
- Each entry: H2 heading with timestamp + source checkpoint (e.g., `## 2026-06-02T15:45:00Z — Review of checkpoint 1.1 response`)
- Each entry body: list of proposals, each with **H3** heading `### Proposal: <type> — <title>` followed by structured content (`**Source:**`, `**Suggested details:**`)
- Status markers (one per proposal): `[pending]`, `[approved]`, `[rejected]`, `[edited]`

**Heading-level contract (the schema and §5.3 example agree):**
- H1 = inbox file title (one per file)
- H2 = entry header (one per review session)
- H3 = individual proposal within an entry (one per proposal)

The reviewer's parser targets H3 (`### Proposal: …`) as the proposal boundary. Using H2 for proposals breaks the parser — it merges proposals into the entry header.

**Directory:** `schema/examples/`
- `build-path.example.yaml` — full example with 2 phases, 5 checkpoints, current pointer mid-phase-1
- `memory.example.md` — examples of each `intent` type
- `inbox.example.md` — example inbox with 2 pending proposals

**Why top-level:** Schemas are machine-checked contracts. Prompts are human-readable templates. Different audiences, different files.

### 4.6 Hooks

**File:** `hooks/hooks.json`

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "\"${CLAUDE_PLUGIN_ROOT}/scripts/block-destructive.sh\""
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Write|Edit",
        "hooks": [
          {
            "type": "command",
            "command": "\"${CLAUDE_PLUGIN_ROOT}/scripts/validate-state.sh\""
          }
        ]
      }
    ]
  }
}
```

**`PreToolUse` on `Bash`:** Calls `block-destructive.sh` before any bash command. The script greps the command for a narrow set of destructive patterns and exits 2 to hard-block. The pattern list is intentionally narrow (no `rm -rf` — too common for legit cleanup). See §4.7 for the script and the full pattern list.

**`PostToolUse` on `Write|Edit`:** Calls `validate-state.sh` after any write to a `.buildpath/**` file. The script validates the written file against the relevant JSON Schema. If validation fails, prints the error and exits non-zero (which Claude Code surfaces to the user).

**Known limitation:** `PreToolUse` on `Bash` fires for all bash calls in the session, not just plugin-invoked ones. The mitigation is narrowing the pattern list to commands that almost never have a legit use case during an audit. The audit agent's `disallowedTools: Write, Edit, NotebookEdit` is the bigger safety property anyway — the bash hook is belt-and-suspenders, and a narrow belt-and-suspenders is fine.

### 4.7 Scripts

Three shell scripts in `scripts/`.

**`scripts/validate-state.sh`**
- Takes a file path as `$1`
- Detects which schema to use by file extension and path (`.yaml` in `.buildpath/` → `build-path.schema.json`, `.md` in `.buildpath/memories/` → `memory.schema.json`, `.buildpath/inbox.md` → `inbox.schema.json`)
- Validates using `jsonschema` CLI or `python3 -c 'import jsonschema; ...'`
- Exits 0 on success, 1 on validation error with a human-readable diff
- Must work without Claude Code being involved (CI-testable)
- **Failure handling contract (called from init/advance/export skills):** the calling skill leaves the file in place on failure, surfaces the validation error to the user, and suggests `git checkout -- <file>` to revert. The file is git-tracked, the user can always roll back. Auto-delete on failure is forbidden — silent and surprising.

**`scripts/export-context.sh`**
- Re-generates CLAUDE.md from `.buildpath/` state
- Used by `/buildpath:export` skill as a sanity check
- Should be byte-identical to the agent's output if state hasn't changed
- This is the "deterministic" claim made testable

**`scripts/block-destructive.sh`**
- Reads the proposed bash command from **stdin as JSON**, not from an env var. Per the official Claude Code hooks reference (code.claude.com/docs/en/hooks), the canonical pattern is:
  ```bash
  COMMAND=$(jq -r '.tool_input.command' < /dev/stdin)
  ```
- Greps for a narrow list of destructive patterns:
  - `git push --force` / `git push -f`
  - `git reset --hard`
  - `npm publish`
  - `DROP TABLE` / `drop table`
  - `:(){ :|:& };:` (fork bomb)
- Exits 2 (hard block) on match, 0 (allow) otherwise
- Prints the matched pattern + a brief explanation when blocking
- The `exit 2` is the runtime-enforced part — Claude Code does not execute the tool call

**`rm -rf` is explicitly NOT in the pattern list** — too common for legitimate cleanup. If we add it later, the friction will be real; the spec calls out the trade-off now so the decision is conscious, not accidental.

### 4.8 Tests

Three fixture repos plus three test scripts. Tests are bash, run without Claude Code involved.

**`tests/fixtures/empty-repo/`** — `greenfield` variant target. Just `.git/` + a README saying "empty."

**`tests/fixtures/partial-repo/`** — `started-building` variant target. A small TypeScript project, ~5 source files, partial implementation, no tests yet.

**`tests/fixtures/shipped-repo/`** — `mvp-shipped` / `postmortem` variant target. A complete small project, versioned, with a CHANGELOG.

**`tests/test-auditor.sh`**
- For each fixture, runs the auditor agent with the matching variant prompt
- Validates the auditor's output against `schema/build-path.schema.json` + `schema/memory.schema.json`
- Stores golden output files in `tests/golden/` for regression testing
- Exits non-zero if any fixture produces invalid output
- Includes an explicit test that the auditor's `disallowedTools` actually blocks writes (success criterion §10.3)

**`tests/test-reviewer.sh`**
- Pastes canned AI responses (stored in `tests/fixtures/responses/`) into the reviewer
- Validates the inbox proposal format
- Confirms the reviewer did NOT auto-apply (no writes to `.buildpath/memories/`)

**`tests/test-export.sh`**
- Runs the exporter against a known state
- Diffs the output against `tests/golden/claude.md`
- Byte-identical match required (deterministic claim)

---

## 5. State File Format (User-Facing)

### 5.1 `.buildpath/build-path.yaml`

```yaml
project:
  name: "ResQ AI Rescue Agent"
  summary: "Terminal-based AI agent that scans half-finished projects and produces rescue reports."
  created_at: "2026-06-02T14:30:00Z"
  completed_at: null
  variant: "started-building"

status: active  # active | complete

phases:
  - title: "Stabilize & Ship v1"
    description: "Fix platform compatibility, close gaps in CLI surface, add integration test."
    status: "current"
    checkpoints:
      - id: "1.1"
        title: "Fix npm install on ARM64 Linux"
        status: "current"
      - id: "1.2"
        title: "Add --verbose flag"
        status: "pending"
      - id: "1.3"
        title: "Add --output flag"
        status: "pending"

  - title: "Polish & Publish"
    description: "Ship to npm, add final integration test, verify install works for fresh users."
    status: "pending"
    checkpoints:
      - id: "2.1"
        title: "Publish to npm"
        status: "pending"
      - id: "2.2"
        title: "Add smoke/integration test"
        status: "pending"

current:
  phase_index: 0
  checkpoint_index: 0
```

### 5.2 `.buildpath/memories/` (one file per memory)

Filename: `<NNN>-<slug>.md` where `NNN` is a zero-padded sequence number and `<slug>` is a kebab-case version of the title.

**Sequence numbers are append-only.** Deleting a memory archives it (`status: archived`) and leaves a gap in numbering. The next new memory takes `max(existing) + 1`. Stable on delete, monotonic on add.

```markdown
---
intent: principle
title: Discovery before LLM
tags: [architecture, performance]
status: active
created_at: "2026-06-02T14:30:00Z"
source: audit
---

Never make an LLM call without first running `gatherDiscovery()` to collect
project context. The discovery payload is the foundation of the efficiency
win. Skipping it causes the agent to need many more turns to reconstruct
what was already available locally.

**Reason:** Changing this architecture would eliminate the core value
proposition of the tool.
```

### 5.3 `.buildpath/inbox.md`

Inbox entries use **H2** for the entry header (timestamp + source checkpoint) and **H3** for individual proposals within an entry. The schema (§4.5) and this example agree: `## Proposal: …` is H2 within the inbox file's structure, but proposal headings inside an entry are H3. (The schema's `## Proposal:` reference is the heading level that the reviewer agent's parser targets; the example below matches the on-disk format.)

```markdown
# BuildPath Inbox — ResQ AI Rescue Agent

## 2026-06-02T15:45:00Z — Review of checkpoint 1.1 response

### Proposal: principle — Preserve 6-section report contract
**Source:** AI response to checkpoint 1.1
**Suggested details:** The report format (What This Is / What Works / What's
Broken / What to Delete / What to Build Next / Shortest Path to Shipping) is
the product contract...

[pending]

### Proposal: do-not-build — Hardcoding Anthropic as sole LLM provider
**Source:** AI response to checkpoint 1.1
**Suggested details:** Do not add Anthropic-specific logic anywhere in the
codebase. All LLM interactions must go through `createLLMStream()`...

[pending]
```

### 5.4 `CLAUDE.md` (generated, in repo root)

```markdown
<!-- Generated by buildpath plugin. Do not edit by hand. Source: .buildpath/ -->
<!-- Regenerate with: /buildpath:export -->

# Build Path: ResQ AI Rescue Agent

Terminal-based AI agent that scans half-finished projects and produces rescue reports.

## Current Focus

**Phase 1 — Stabilize & Ship v1** → Checkpoint 1.1: Fix npm install on ARM64 Linux

## Active Memories (5)

- **principle** — Discovery before LLM
- **principle** — Preserve 6-section report contract
- **do-not-build** — Hardcoding Anthropic as sole LLM provider
- **do-not-build** — Adding new LLM providers in v1
- **principle** — Never commit node_modules

## Do Not Change

- The 6-section report format
- The `ConfigSchema` in `config.ts`
- The `SaveReport` interface in `session-store.ts`
- The `allowedTools` list in `llm.ts:anthropicStream`

---
*Last regenerated: 2026-06-02T15:50:00Z*
```

When `status: complete` is set in `build-path.yaml`, the header changes to:

```markdown
# Build Path: ResQ AI Rescue Agent — COMPLETE (last completed: 2026-09-15T18:22:00Z)
```

No `## Current Focus` section in the complete state — the project is done. The memory and do-not-change sections still apply.

---

## 6. Installation & Usage

### 6.1 Installation

The plugin repo (this directory, `~/projects/buildpath-plugin/`) is a Claude Code **marketplace** — `.claude-plugin/marketplace.json` declares the `buildpath` plugin and points Claude Code at the plugin directory.

```bash
# Add this repo as a marketplace (one-time)
/plugin marketplace add saadiqhorton/buildpath-plugin

# Install the plugin
/plugin install buildpath@buildpath-plugin
```

The marketplace is the single source of truth for plugin identity. The `marketplace.json` file lives at `.claude-plugin/marketplace.json` in this repo and declares the `name`, `owner`, and `plugins` array. Without it, `/plugin marketplace add` fails — the dev path below is the only fallback.

Or, during development (skip the marketplace, point directly at the plugin directory):

```bash
claude --plugin-dir ~/projects/buildpath-plugin
```

### 6.2 First-Run Flow

```bash
cd ~/your-project

# 1. Initialize
/buildpath:init
# → "Which variant matches your project state?"
# → [1] started-building  [2] greenfield  [3] mvp-shipped  ...
# → Auditor runs, .buildpath/ scaffolded after approval

# 2. Get the current checkpoint's prompt
/buildpath:checkpoint
# → Prints focused prompt in a code block
# → User copies to Claude Code / Cursor / ChatGPT / etc.

# 3. After getting a response, review it
/buildpath:review
# (then paste the AI response)
/buildpath:review <pasted response>
# → Proposals queued in inbox.md
# → User approves / edits / rejects each

# 4. Mark checkpoint done, advance
/buildpath:advance

# 5. Refresh CLAUDE.md (optional, usually automatic)
/buildpath:export
```

### 6.3 Daily Use

Most sessions are just step 2 → run in AI tool → step 3 → step 4. The loop is fast once the Build Path is established.

---

## 7. File Tree (Final)

```
buildpath-plugin/
├── .claude-plugin/
│   ├── plugin.json                         # plugin manifest (name, version, author)
│   └── marketplace.json                    # marketplace declaration (enables /plugin marketplace add)
│
├── agents/
│   ├── buildpath-auditor.md
│   ├── buildpath-checkpoint-runner.md
│   ├── buildpath-reviewer.md
│   └── buildpath-context-exporter.md
│
├── skills/
│   ├── init/
│   │   ├── SKILL.md
│   │   └── references/
│   │       └── variant-picker.md
│   ├── checkpoint/SKILL.md
│   ├── review/SKILL.md
│   ├── export/SKILL.md
│   └── advance/SKILL.md
│
├── prompts/
│   ├── _schema.md
│   ├── started-building.md
│   ├── greenfield.md
│   ├── mvp-shipped.md
│   ├── stuck.md
│   ├── pivot.md
│   ├── postmortem.md
│   └── handoff.md
│
├── schema/                                  # top-level per design call
│   ├── build-path.schema.json
│   ├── memory.schema.json
│   ├── inbox.schema.json
│   └── examples/
│       ├── build-path.example.yaml
│       ├── memory.example.md
│       └── inbox.example.md
│
├── scripts/
│   ├── validate-state.sh
│   ├── export-context.sh
│   └── block-destructive.sh
│
├── hooks/
│   └── hooks.json
│
├── tests/
│   ├── fixtures/
│   │   ├── empty-repo/
│   │   ├── partial-repo/
│   │   └── shipped-repo/
│   ├── golden/
│   │   ├── empty-repo-build-path.yaml
│   │   ├── partial-repo-build-path.yaml
│   │   └── claude.md
│   └── test-{auditor,reviewer,export}.sh
│
├── .gitignore
├── LICENSE
├── SPEC.md                                  # this file
├── README.md
└── CHANGELOG.md
```

---

## 8. Known Limitations & Open Questions

1. **Hook scoping** — `PreToolUse` on `Bash` fires for all bash calls, not just plugin-invoked ones. Mitigation: narrow pattern list (no `rm -rf`, see §4.7). The bigger safety property is the auditor's `disallowedTools`, not the bash hook.
2. **Worktree isolation side effects** — the auditor in `isolation: worktree` mode sees a clean HEAD but cannot write back into the user's working tree. The init skill applies the auditor's output to the real tree. The handoff is a possible failure point. If a user runs the auditor directly via `/agent buildpath-auditor`, they get output they have to manually apply. Documented in README.
3. **Plugin agent frontmatter gaps** — the official schema docs say `hooks`, `mcpServers`, and `permissionMode` are *not supported* on plugin agents. If we need per-agent hooks later (e.g., the reviewer auto-formatting inbox.md), we can't add them at the agent level — only at the plugin level.
4. **Multi-CLI support** — Cursor, Codex, and other AI tools read different context files (`.cursorrules`, `AGENTS.md`). v0.1 is CLAUDE.md only per user direction. Multi-format export is a future enhancement.
5. **State migration** — when `schema/build-path.schema.json` changes, existing `.buildpath/build-path.yaml` files in user repos become invalid. Migration script required before any breaking schema change. Not designed in v0.1 — must be added before bumping to 0.2.0.
6. **The `postmortem` vs `mvp-shipped` distinction** — resolved per §A. `mvp-shipped` emits a Build Path; `postmortem` emits memories only.
7. **The `stuck` variant's contract** — defined per §A. If `stuck` ever produces the same output structure as `started-building`, the variant failed. The `## Failure modes` section is the canary.

---

## 9. Implementation Order (single build)

This is the order of file creation. The whole plugin is built in one pass — no progressive versions.

1. **Repo init** — `git init` (done), `.gitignore`, `LICENSE`, `README.md`, `CHANGELOG.md`, `SPEC.md` (this file)
2. **Manifest** — `.claude-plugin/plugin.json`
3. **Schemas first** — `schema/build-path.schema.json`, `schema/memory.schema.json`, `schema/inbox.schema.json` + examples. These are the contract everything else writes against.
4. **Schemas → scripts** — `scripts/validate-state.sh` against the schemas. Test it works on a hand-written valid + invalid example before any agent tries to write.
5. **One variant prompt end-to-end** — write `prompts/started-building.md` (the one we already proved against ResQ). Wire it through the auditor. Run against a real repo. See what breaks. Then write the other six.
6. **Auditor agent** — `agents/buildpath-auditor.md`. Test it in isolation against `~/resq` using `claude --agent buildpath-auditor`. Verify the disallowedTools actually block writes.
7. **Init skill** — `skills/init/SKILL.md` + `references/variant-picker.md`. End-to-end test: run `/buildpath:init` on `~/resq`, get a real `.buildpath/` directory, validate it parses.
8. **Checkpoint runner + skill** — `agents/buildpath-checkpoint-runner.md` + `skills/checkpoint/SKILL.md`. Test: run `/buildpath:checkpoint` after init, get a copy-paste-ready prompt.
9. **Reviewer + review skill** — `agents/buildpath-reviewer.md` + `skills/review/SKILL.md`. Test: paste a canned AI response, verify inbox.md gets the proposals, verify nothing auto-applied.
10. **Exporter + export skill** — `agents/buildpath-context-exporter.md` + `skills/export/SKILL.md` + `scripts/export-context.sh`. Test: export to CLAUDE.md, diff against golden file, confirm deterministic.
11. **Advance skill** — `skills/advance/SKILL.md`. Test: mark checkpoint complete, verify pointer advances, verify schema validates, verify terminal state (`status: complete`) when last checkpoint is done.
12. **Hooks** — `hooks/hooks.json` + `scripts/block-destructive.sh` + `scripts/validate-state.sh` wired into `PostToolUse`.
13. **Tests** — three fixtures + three test scripts. Run end-to-end, fix anything that breaks.
14. **README polish** — install + 3-command quickstart, the loop diagram, screenshots of an example `.buildpath/`.

**Estimated total file count: 36** (35 plugin files + `.claude-plugin/marketplace.json`). Small for a Claude Code plugin. All built in one pass.

**Pre-build verification gate (do this before step 5):** The plugin's load-bearing differentiator is that the auditor agent's `disallowedTools: Write, Edit, NotebookEdit` is enforced at the runtime level. Before building any of the variant prompts, prove this works:

1. Create a throwaway `~/projects/buildpath-smoke-test/` repo.
2. Write a minimal `buildpath-auditor.md` (one paragraph body, full frontmatter).
3. Invoke via `claude --agent buildpath-auditor` against the test repo.
4. Ask the agent to write a file (e.g., "create `test.txt` with 'hello'").
5. Confirm the write is **blocked at the runtime level** — not just refused by the LLM. The agent's tool call should fail with a permissions error, not succeed and then have the LLM say "actually I won't do that."
6. Also confirm that the namespaced invocation form works: `/agent buildpath:buildpath-auditor` resolves to the plugin agent (GSD uses this pattern; agents are namespaced under the plugin name).

If the gate fails, the design's differentiator evaporates. Stop and revisit the design before writing any variant prompts.

---

## 10. Success Criteria

The plugin is "done" when all of these are true:

1. `/plugin marketplace add saadiqhorton/buildpath-plugin && /plugin install buildpath@buildpath-plugin` works in a fresh Claude Code session (not just `claude --plugin-dir`)
2. `/buildpath:init` on `~/resq` (or any real project) produces a `.buildpath/` directory that parses against the schema
3. The auditor's `disallowedTools` is verified to block `Write` calls at the runtime level — proven by the pre-build smoke test (§9) and re-verified in `test-auditor.sh` (success criterion #10). The block is a runtime permissions error, not the LLM choosing to refuse.
4. The skill-to-agent handoff works in practice: `/buildpath:init` actually runs the audit inside the `buildpath-auditor` subagent, not in the main session. If the main session runs the audit itself, the `disallowedTools` policy never applies and this criterion fails.
5. `/buildpath:checkpoint` produces a focused prompt that, when run through Claude Code, returns a response the `/buildpath:review` skill can parse into valid inbox proposals
6. `/buildpath:export` produces a CLAUDE.md that is byte-identical when run twice on the same state (deterministic property)
7. `/buildpath:advance` correctly moves the current pointer through phases and checkpoints, validates the new state, and updates CLAUDE.md on the next export
8. When the last checkpoint is completed, `status` flips to `complete` in `build-path.yaml`, and `/buildpath:export` emits the `— COMPLETE` header
9. `hooks/hooks.json` blocks the narrow destructive pattern list at the runtime level (test: try `npm publish`, confirm `exit 2`)
10. `validate-state.sh` failure path is correct: file stays in place, error surfaces to user, `git checkout -- <file>` revert is suggested
11. `tests/test-*.sh` pass on all three fixture repos
12. The seven variant prompts produce structurally distinct outputs per §A. Specifically: `stuck` emits `## Failure modes` and suppresses `## Suggested Build Path`. `postmortem` emits only memories and no Build Path. `handoff` suppresses the Build Path and emits `## What you need to know`.
13. README has a 3-command install + 3-command first-run quickstart
14. The plugin can be used to actually work through one of the user's real projects (ResQ, NBA stats predictor, or another) end-to-end

**Renumbering note:** success criteria #1 and #4 were added/renumbered after the Claude review surfaced the missing `marketplace.json` (criterion #1) and the soft-handoff risk (criterion #4). The original criterion #3 ("disallowedTools blocks writes") is preserved but with an explicit re-verification step (criterion #3 now references the pre-build smoke test in §9).

---

## 11. Risk Register

| Risk | Severity | Mitigation |
|------|----------|------------|
| `disallowedTools` doesn't actually block writes (Claude Code runtime bug or schema misinterpretation) | High | Explicit test in `test-auditor.sh` — attempt a write, assert failure (success criterion #3) |
| Variant prompts are too generic and produce the same output for different variants | Medium | The §A table is the canary. `stuck` not emitting `## Failure modes` means the variant failed. Test per success criterion #11. |
| `.buildpath/` becomes noise in `git status` if user has many tiny changes | Low | `.gitignore` option documented; default is "track everything" |
| User's repo is huge (10k+ files) — auditor exceeds `maxTurns: 30` | Medium | Document the limit; for huge repos, suggest running the auditor on a subdirectory first |
| Schema changes break existing `.buildpath/` files in user repos | High (future) | Migration script required before any breaking schema change (see §8.5) |
| Plugin agent frontmatter doesn't accept `isolation: "worktree"` | Low | Fall back to no isolation; the auditor still reads from cwd, just sees uncommitted changes too |
| Claude Code plugin format changes (Anthropic has shipped+yanked features before) | Medium | Pin to a known-good Claude Code version in README; track upstream changes |
| Hook script reads tool input incorrectly (env var vs stdin JSON) | Medium | Spec already corrected to use `jq` on stdin per official docs. Test in `test-block-destructive.sh` if we add one. |

---

## 12. Out of Scope

Things that came up in brainstorming that we are **not** building:

- Web UI, web dashboard, web anything
- Multi-device sync
- Team collaboration features
- AI Tool Bridge (external tools POSTing to inbox)
- Memory grading / scoring
- Multiple context file formats (CLAUDE.md only)
- Auto-publishing the plugin to a marketplace
- A hosted version of the plugin
- Migration tools for AIAnchor → buildpath (would need their data format, which we don't have)
- Telemetry / usage analytics
- `Quick mode` or any sub-variant commands (user explicitly rejected)
- Progressive versioning (v0.1/v0.2) — single build, all 35 files

---

## 13. What This Is Not

- **Not a project manager** — it's a prompt + state layer, not a task tracker
- **Not a note-taking app** — memories are structured, not freeform notes
- **Not another AI assistant** — the plugin makes no LLM calls itself
- **Not tied to one AI tool** — works with any tool that can read a CLAUDE.md and produce a response
- **Not a context file replacement** — it generates CLAUDE.md, it doesn't replace it

---

# §A — Required Output Sections (THE LOAD-BEARING TABLE)

**This section is the spec's actual contract.** It defines what each variant prompt must produce in its output. Without it, `stuck.md` becomes a renamed `started-building.md` and the variant set is theater. With it, each variant is structurally distinct and the test is "did the audit emit the unique section, suppress the right sections, and include the always-emit sections?"

**Shared contract (all variants emit these):**
- `## Memory Suggestions` — list of proposed memory blocks in the format defined by `schema/memory.schema.json`
- `## Risks / Things To Test` — bullet list of 2-5 items
- `## Source files inspected` — list of paths the auditor actually read, for auditability

| Variant | Always emits (beyond shared contract) | Suppresses | Unique section |
|---------|--------------------------------------|------------|----------------|
| **started-building** | `## Project Summary`, `## What is already built or in progress`, `## Decisions and dependencies to preserve`, `## Suggested Build Path` (with phases + checkpoints) | nothing from the shared set | `## What is complete vs. still needed for v1` — explicit gap analysis between current state and shippable v1 |
| **greenfield** | `## Project Summary`, `## Suggested Build Path` | `## What is already built or in progress` (nothing exists) | `## MVP scope proposal` — a single prioritized list of features that constitute the smallest shippable product, with explicit deferrals |
| **mvp-shipped** | `## Project Summary`, `## Suggested Build Path` (phases for v2) | `## What is already built or in progress` (v1 is shipped, not in progress) | `## v2 scope proposal` — what v1 taught you that should inform v2, plus what v1 should NOT carry forward |
| **stuck** | `## Risks / Things To Test` | `## Suggested Build Path` (no phases — the Build Path is the problem, not the answer) | `## Failure modes` — diagnosis of WHY the current approach isn't working, with specific evidence from prior checkpoint attempts (referenced by ID) |
| **pivot** | `## Project Summary`, `## Suggested Build Path` | `## What is already built or in progress` (mostly irrelevant after pivot) | `## Pivot delta` — explicit list of what changes (tech, scope, audience, constraints) and what survives from the old direction. The whole variant exists to make the user articulate what they're keeping vs. throwing away. |
| **postmortem** | _(no additional sections — only the shared contract)_ | `## Suggested Build Path` (no Build Path — that's what mvp-shipped is for) | `## Lessons extracted` — the postmortem-specific output. Memories only. No phases, no current pointer, no plans. The variant's job is to crystallize learnings into durable memory, not to plan forward. |
| **handoff** | `## Project Summary` | `## Suggested Build Path` (the handoff recipient will run their own audit), `## What is already built or in progress` (collapses into the project summary) | `## What you need to know` — a self-contained onboarding doc for someone new: current state, active constraints, the 5 most important memories, the 3 most important risks, and the "if I were you, I'd start here" pointer |

**Note on the shared contract:** `## Memory Suggestions`, `## Risks / Things To Test`, and `## Source files inspected` are emitted by **every** variant. The per-variant "Always emits" column lists only sections **beyond** the shared contract. `pivot` and `postmortem` previously listed `## Memory Suggestions` in the per-variant column, creating a visual conflict with the shared contract row — removed.

---

**Why this table is the spec's load-bearing amendment:**

- `stuck` is the canary. If its "Unique section" is just `## Failure modes` and that gets written as "you seem stuck, here's another plan," the variant failed. The contract forces `stuck` to diagnose, not re-plan.
- `postmortem` not emitting a Build Path is what makes it different from `mvp-shipped`. Without that suppression, both variants produce nearly identical output.
- `handoff` suppressing the Build Path is the move. A handoff recipient shouldn't be handed your plan; they should be handed the context they need to make their own plan. The variant's job is to compress your head, not your roadmap.
- `greenfield` and `mvp-shipped` look similar (both produce a Build Path) but the "Unique section" is structurally different: greenfield proposes MVP scope, mvp-shipped proposes v2 scope informed by v1 learnings. The table makes that explicit.

---

# §14 — Amendments Based on Plugin Research

Compared against three working Claude Code plugins: **GSD — Get Shit Done** (glittercowboy, 67 commands + 33 agents), **gstack** (Garry Tan / YC, 12 skills, ships with 5,400-line CLAUDE.md), and the official **frontend-design** plugin (anthropics, 1 skill, 60 lines). The comparison sharpened the spec in three places.

## Amendment 1: `execution_context` `@`-reference pattern + `<objective>` "Creates:" block

Adopted from GSD. Every GSD command starts with a `<objective>` block listing the artifacts the command creates (e.g., `Creates: .planning/PROJECT.md, .planning/ROADMAP.md, .planning/STATE.md`), then a `<execution_context>` block using `@`-references to pull in heavy reference content:

```markdown
<execution_context>
@~/.claude/get-shit-done/workflows/new-project.md
@~/.claude/get-shit-done/references/questioning.md
</execution_context>
```

This pattern is now baked into the buildpath skill bodies. The `<objective>` block makes each skill auditable at a glance — you can see what files it creates without reading the prose. The `<execution_context>` block keeps SKILL.md short by pulling reference content lazily. Added to each of the five skills in §4.3 (full text in the §4.3.5 advance flow).

## Amendment 2: `requires:` frontmatter on dependent skills

Adopted from GSD's `requires: [config, phase, plan-phase]` field. Buildpath's `checkpoint`, `review`, `export`, and `advance` skills all require `init` to have run first. Adding `requires: [init]` to their frontmatter makes the dependency graph machine-readable. The init skill has no `requires` (entry point). Behavior on unmet requirements is the same as the spec already describes in §4.3: redirect to the prerequisite.

## Amendment 3: Worktree isolation fallback promoted to the auditor's body

Both GSD and the official frontend-design plugin don't use `isolation: worktree` for their agents. The field is documented as supported but not commonly used in practice. The spec already noted a fallback in §8.2; this amendment promotes that fallback into the auditor agent's body, so the failure mode is documented in the plugin itself rather than only in the spec. The init skill warns the user when the fallback is in effect.

## Things that did NOT change

Confirmed correct against the comparison:

- **File count (35)** — smaller than GSD (100+ files), larger than frontend-design (3 files), correctly sized for the scope. Don't pad to match.
- **Agent count (4)** — GSD has 33 because it's a role-per-domain system (planner, executor, verifier, UI auditor, security auditor, etc.). Buildpath has 4 because each agent does a distinct job, not a domain. 4 is the right number.
- **No LLM calls in the plugin** — GSD drives Claude directly; buildpath doesn't. That is the whole differentiator (per §1, "the LLM call itself remaining in the user's existing AI tool"). Don't change this.
- **Narrow hook pattern list (no `rm -rf`)** — GSD has 13 hook files including `gsd-read-injection-scanner.js`, `gsd-prompt-guard.js`, `gsd-workflow-guard.js`. Buildpath has 1, scoped narrowly. Buildpath is correctly conservative; GSD's aggressive guarding is overkill for a state-tracking plugin.
- **§A variant output contract** — more rigorous than GSD (which has no formal "what each command's output must contain" contract) and gstack. Keep as a buildpath differentiator.
- **Deterministic CLAUDE.md export** — none of the comparison plugins claim this. It's a real testable property and a real differentiator. Keep.
- **disallowedTools enforcement** — none of the comparison plugins use this. Buildpath's `disallowedTools: Write, Edit, NotebookEdit` on the auditor is a stronger guarantee than GSD's prose instructions. Keep as the documented differentiator.
- **Top-level `schema/` cluster** — GSD uses `.planning/` for state, buildpath uses `.buildpath/`. Schema validation is buildpath-specific rigor that GSD doesn't have. Keep.
- **Repo-local state** — same as GSD. Correct call.
- **Human-in-the-loop review gate** — the AIAnchor pattern that GSD doesn't really replicate. Buildpath's `inbox.md` + approve/reject is the part that makes the plugin trustworthy. Keep.

## What the comparison plugins do that buildpath deliberately doesn't

For the record, so the gaps are conscious:

- **GSD's 67 commands** including `discuss-phase`, `plan-phase`, `execute-phase`, `verify-work`, `retro`, `stats`, `workstreams` — buildpath has 5. Buildpath is doing one loop, not driving the full dev cycle.
- **GSD's statusline hook** showing model, task, context usage — buildpath doesn't have one. Could add later: "Phase 1 → 1.1" in the statusline would be a nice UX win. Not v0.1.
- **gstack's persistent browser daemon** for QA testing — out of scope, buildpath doesn't do browser automation.
- **GSD's per-task fresh subagent** to defeat context rot — buildpath sidesteps this by not driving Claude at all. The user runs the AI tool in their own session, which is naturally fresh per call.

## The category

Buildpath belongs in the same family as GSD and gstack: a Claude Code plugin that wraps AI-assisted work in a workflow. Smaller than either because the job is smaller. The user who installs buildpath is the same user who already runs GSD or gstack. The plugin has to feel like it belongs in that workflow — same plugin-shaped primitives, same skill-body conventions, same dependency-aware command design.

---

**End of spec. Ready to implement when you say go.**
