---
name: buildpath:init
description: Initialize a buildpath workflow in the current repo. Scaffolds .buildpath/ from a variant audit.
allowed-tools: [Read, Bash, Task, AskUserQuestion]
requires: []
---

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
@~/.claude/plugins/buildpath/scripts/validate-state.sh
</execution_context>

# buildpath:init

This skill scaffolds `.buildpath/` in the current repository by orchestrating
the `buildpath-auditor` agent, presenting its structured output to the user,
and (on approval) writing the state to disk and validating it against the
schema. The flow is per spec §4.3.1.

## Tool semantics (per spec §4.3.5)

`allowed-tools` is an **additive allowlist** — it auto-approves the listed
tools without per-use prompts but does NOT block other tools. The real
write restriction in this flow lives on the auditor's `disallowedTools:
Write, Edit, NotebookEdit`, enforced by the runtime. This skill keeps
`Write` and uses it in Step 5.

`requires: []` is self-documentation. This skill is the entry point — no
prerequisites. Other skills (checkpoint, review, export, advance) require
`init` first; their bodies enforce that redirect.

`Task` is the canonical subagent-spawning tool. The auditor is spawned via
`Task`.

## Step 1: Check for existing `.buildpath/`

Use `Bash` to detect whether `.buildpath/` is already present:

```bash
test -d .buildpath && echo "EXISTS" || echo "MISSING"
```

- If `MISSING`: continue to Step 2.
- If `EXISTS`: use `AskUserQuestion` to ask the user whether they want to
  (a) **re-derive** — run a full re-audit and overwrite the existing state,
  or (b) **archive and restart** — move the existing `.buildpath/` to
  `.buildpath-archive-<YYYY-MM-DD>/` and then init fresh. Do not silently
  overwrite.

## Step 2: Pick a variant

Load the variant picker (already @-referenced in `<execution_context>` above)
and walk the user through the 4-question flow in
`references/variant-picker.md`. The picker ends at one of the 7 variants:

- `started-building`, `greenfield`, `mvp-shipped`, `stuck`, `pivot`,
  `postmortem`, `handoff`

Use `AskUserQuestion` for each question in the picker. Capture the chosen
variant name — it is passed to the auditor in Step 3 and it is the value of
`project.variant` in the Build Path YAML.

## Step 3: Invoke the auditor agent

Use the `Task` tool to spawn `buildpath-auditor` as a subagent. Pass it:

- The chosen variant name (so it loads `prompts/<variant>.md`).
- `{{repo_path}}` — the current working directory (absolute path).
- `{{user_context}}` — any free-text context the user supplied at init time.
  May be empty.

The auditor has `disallowedTools: Write, Edit, NotebookEdit` and
`isolation: worktree` in its own frontmatter. Do not override these — they
are the actual policy (spec §3.3). The auditor emits structured text, not
files.

**Worktree isolation unavailable?** Some Claude Code runtimes strip the
`isolation: worktree` flag from plugin agents. The auditor's body detects
this and emits the warning: "Worktree isolation unavailable — auditing the
working tree as-is, including any uncommitted changes." If you see that
warning, surface it to the user before Step 4. Do not silently continue.

## Step 4: Present the auditor's output

The auditor returns structured markdown (not a file) with the §A section
contract. Re-format it for the user in this order:

1. **Project summary** at the top (1–2 sentences).
2. **Build Path YAML** in a fenced ```yaml code block.
3. **Memory suggestions** as a numbered list, each item showing `intent`
   and `title` (so the user sees the slug for the filename).
4. **Risk items** as a bulleted list, each phrased as a testable concern.
5. **The variant's unique section** verbatim (e.g. `## Failure modes` for
   `stuck`, `## Lessons extracted` for `postmortem`, `## What you need to
   know` for `handoff`).
6. **Source files inspected** for auditability — the auditor's evidence trail.

Then ask the user with `AskUserQuestion`:

- (a) **Approve as-is** — write everything to `.buildpath/` and validate.
- (b) **Edit something first** — user names what to change; you re-prompt or
  edit the proposed YAML/memories by hand before writing.
- (c) **Reject and re-audit** — re-run Step 3 with the same variant (or a new
  one if the user wants to switch).

## Step 5: Write state to disk (after approval)

After the user approves (option a or a successful edit pass):

1. `mkdir -p .buildpath/memories`.
2. Write `.buildpath/build-path.yaml` from the approved Build Path YAML.
3. For each approved memory suggestion, write
   `.buildpath/memories/<NNN>-<slug>.md` with YAML frontmatter (`intent`,
   `title`, `status: active`, `created_at`, `source: audit`, plus any
   `tags`/`reason`) and a short body. Sequence starts at `001` and
   increments. Slug is kebab-case, max 60 chars.
4. Write `.buildpath/inbox.md` with H1 `# BuildPath Inbox — <project name>`
   and no entries.

All writes use the `Write` tool. The auditor's `disallowedTools: Write,
Edit, NotebookEdit` does not apply here.

## Step 6: Validate state

Use `Bash` to run `validate-state.sh` against every written file:

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/validate-state.sh .buildpath/build-path.yaml
${CLAUDE_PLUGIN_ROOT}/scripts/validate-state.sh .buildpath/inbox.md
# one invocation per memory file
for f in .buildpath/memories/*.md; do
  ${CLAUDE_PLUGIN_ROOT}/scripts/validate-state.sh "$f"
done
```

- **Validation succeeds**: print a success summary (project name, phase
  count, checkpoint count, memory count).
- **Validation fails**: **per spec §4.7, do NOT auto-delete the file.** The
  state is git-tracked; leave the file in place, surface the validator's
  error message to the user, and suggest `git checkout -- <file>` to revert
  the offending file before re-running init. The user decides whether to
  fix, revert, or re-audit.

## Step 7: Print next steps

Tell the user:

- "Run `/buildpath:checkpoint` to get the focused prompt for the current
  checkpoint."
- Note that running it for the first time kicks off the loop: **init →
  checkpoint → run in AI tool → review → advance**. The first time through,
  expect to copy the prompt into your AI tool of choice, then come back
  with the response and run `/buildpath:review`.

## Edge cases

- **`.buildpath/` already exists**: handled in Step 1. Re-derive overwrites;
  archive-and-restart moves the directory out of the way first.
- **User rejects the audit in Step 4 (option c)**: re-run from Step 3 with
  the same variant, or loop back to Step 2 if the user wants to pick a
  different one.
- **Validation failure in Step 6**: do NOT auto-delete. Leave the file on
  disk, surface the validator's error, suggest `git checkout -- <file>` to
  revert.
- **Auditor emits a Build Path for a no-Build-Path variant** (`stuck`,
  `postmortem`, `handoff`): a bug in the auditor, not a user error. The §A
  table suppresses `## Suggested Build Path` for those variants. Surface
  the inconsistency and re-audit with the same variant.
- **Worktree isolation unavailable** (warning from Step 3): warn the user
  that the audit may have seen uncommitted changes; they may want to commit
  or stash before re-auditing.
