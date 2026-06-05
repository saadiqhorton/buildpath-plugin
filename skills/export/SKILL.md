---
name: buildpath:export
description: Export .buildpath/ state to a self-contained markdown file for handoff to a fresh AI session.
allowed-tools: [Read, Bash, Write, Task]
requires: [init]
---

<objective>
Export the current buildpath state to a single self-contained markdown file
ready to paste into a fresh AI session.

**Reads:**
- `.buildpath/build-path.yaml` — phases, checkpoints, status
- `.buildpath/memories/*.md` — active + archived memories
- `.buildpath/inbox.md` — pending + processed proposals

**Creates:**
- `<user-specified path>` (default: `.buildpath/context-export.md`) — the consolidated markdown
</objective>

<execution_context>
@~/.claude/plugins/buildpath/agents/buildpath-context-exporter.md
@~/.claude/plugins/buildpath/scripts/export-context.sh
</execution_context>

# buildpath:export

Writes a single self-contained markdown file capturing the current state of
`.buildpath/`. The file is intended for paste into a fresh AI session (or a
project handoff) so the next session can pick up where the previous one left off.

Per spec §4.3.4, the "deterministic" claim is the load-bearing part: the
script and the agent emit the same output for the same state, byte-for-byte.
The script is the **format oracle**; the agent is a redundant path that
proves the same format can be produced from natural-language instructions.

## Tool semantics

`allowed-tools: [Read, Bash, Write, Task]` — `Read` for state, `Bash` for the
script invocation, `Write` for the output file, `Task` for the optional agent
invocation. No `AskUserQuestion` needed — the only interactive moment is the
output-path question in Step 2, handled with plain text.

`requires: [init]` is self-documentation. The runtime does not enforce it.
The real prerequisite check is Step 1 below.

## Step 1: Check prerequisite

```bash
test -f .buildpath/build-path.yaml && echo "OK" || echo "MISSING"
```

If `MISSING`: print `"Run /buildpath:init first to scaffold .buildpath/"`
and stop. Do not invoke the script or the agent.

## Step 2: Get the output path

- `$ARGUMENTS` non-empty → use it as the output path. Common values:
  `.buildpath/context-export.md` (default), `CLAUDE.md` (project root),
  or any other path.
- `$ARGUMENTS` empty → ask `"Where to write? Default: .buildpath/context-export.md"`.
  Empty reply / "default" / "enter" → use the default.

If the chosen path already exists, mention it and confirm before overwriting
(the script enforces this via `--force`).

## Step 3: Run the script (the deterministic oracle)

This is the load-bearing step. The script's output IS the export.

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/export-context.sh \
  .buildpath/build-path.yaml \
  <output-path>
```

If `<output-path>` already exists and the user confirmed overwrite, add
`--force`:

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/export-context.sh --force \
  .buildpath/build-path.yaml \
  <output-path>
```

The script prints `export-context: wrote <N> lines to <path>` to stderr on
success. If it errors, surface the error to the user and stop — do not fall
through to the agent.

## Step 4: (Optional) Invoke the agent for verification

The agent `buildpath-context-exporter` produces the same output from
natural-language instructions. Invoking it in addition to the script is
useful for catching format drift early (script and agent disagree → bug
in the agent body), streaming the export interactively, or running on
systems where bash is unavailable.

Use `Task` to spawn `buildpath-context-exporter` with the path to
`.buildpath/`. The agent returns the markdown in its response.

## Step 5: Compare for sanity (the load-bearing assertion)

Per spec §4.7: the script and the agent's output must be functionally
equivalent. If you invoked the agent in Step 4, compare:

```bash
diff <(script_output) <(agent_output)
```

Should be empty for unchanged state. The script's output is authoritative;
the agent is a redundant verification path.

**The canary:** if the user reports a "the export looks different" bug,
that means either (a) the script and the agent disagree on format — fix
the agent body to match the script, or (b) input changed between runs.

## Step 6: Print summary

```
Wrote <N> phases, <M> checkpoints, <K> active memories, <J> archived memories, inbox: <Y/N> to <path>
```

Re-read the written file (or count from the same state) to fill in the
counts. `<Y/N>` is `Y` if `## Inbox` contains content other than
"No inbox file.", else `N`.

## Edge cases

- **Output file exists** → ask before overwriting; if confirmed, pass
  `--force` to the script.
- **No memories / no inbox / no phases / no risks** → script handles each
  with the appropriate "No X." placeholder.
- **Validate first** → run `validate-state.sh .buildpath/build-path.yaml`
  before exporting. If it fails, refuse to export and surface the error.
  Memory and inbox validation are not required (the script reads them as
  raw text) but the YAML state file is — without it there is no project
  name, no current pointer, no phases to render.
- **`--stdout`** → user wants the markdown in the terminal, not a file.
  Pass `--stdout` to the script and print the stdout to the user via the
  `Bash` tool's output. No `Write` happens.

## What this skill does NOT do

- Apply any state changes. Export is read-only of `.buildpath/`.
- Edit memory files or `build-path.yaml`.
- Suggest next steps. Export is a snapshot, not a planning aid.
