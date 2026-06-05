---
name: buildpath:checkpoint
description: Get the focused prompt for the current checkpoint. Reads .buildpath/ state, composes a prompt combining checkpoint text + active memories + guardrails, emits a code block ready to copy.
allowed-tools: [Read, Bash, Task]
requires: [init]
---

<objective>
Get the focused prompt for the current buildpath checkpoint.

**Reads:**
- `.buildpath/build-path.yaml` — current pointer
- `.buildpath/memories/*.md` — active memories (filtered to status: active)

**Emits:**
- A single markdown code block: the focused prompt, ready to copy into any
  AI tool
</objective>

<execution_context>
@~/.claude/plugins/buildpath/agents/buildpath-checkpoint-runner.md
</execution_context>

# buildpath:checkpoint

This skill composes the focused prompt for the active checkpoint by delegating
to the `buildpath-checkpoint-runner` agent, which reads `.buildpath/` state
and emits a copy-paste-ready markdown code block. The flow is per spec
§4.3.2.

## Tool semantics (per spec §4.3.5)

`allowed-tools: [Read, Bash, Task]` is an additive allowlist — it
auto-approves the listed tools without per-use prompts but does NOT block
others. This skill uses `Bash` for the prereq check and `Task` to spawn the
subagent; the runner itself does not need `Write` (advancing the pointer is
the `advance` skill's job, not this one).

`requires: [init]` is self-documentation. The runtime does not parse or
enforce it. The actual prerequisite check is Step 1 below.

## Step 1: Check prerequisite

Use `Bash` to test for `.buildpath/build-path.yaml`:

```bash
test -f .buildpath/build-path.yaml && echo "OK" || echo "MISSING"
```

- If `MISSING`: print "Run /buildpath:init first to scaffold .buildpath/"
  and stop. Do not invoke the agent.
- If `OK`: continue to Step 2.

## Step 2: Parse $ARGUMENTS

`$ARGUMENTS` is everything after `/buildpath:checkpoint ` in the user's
invocation.

- If empty: pass empty string to the agent (current checkpoint).
- If non-empty: pass it as the requested checkpoint id (e.g., "2.3").

Do not validate the checkpoint exists here — let the agent handle that and
surface its error message.

## Step 3: Invoke the agent

Use the `Task` tool to spawn `buildpath-checkpoint-runner` as a subagent.
Pass the working directory + the requested checkpoint id (or empty string).

The agent has no `disallowedTools` — it just reads state and emits text. It
runs in this worktree, not an isolated one (no `isolation: worktree` in its
frontmatter; per spec §4.2.2, this is templating work, not auditing work).

## Step 4: Print the output

The agent returns a markdown code block containing the focused prompt.
Print it directly to the user, no editing.

After the code block, add guidance:

- "Copy this prompt into your AI tool of choice (Claude Code, Cursor,
  ChatGPT, etc.)."
- "When you have a response, run /buildpath:review and paste it back."
- If `$ARGUMENTS` was used: "Note: this is checkpoint <id>, not the current
  pointer. The pointer will advance when you /buildpath:advance."

## Edge cases

- **Missing `.buildpath/`** → Step 1 message, stop.
- **`$ARGUMENTS` references non-existent checkpoint** → agent reports, lists
  available.
- **`$ARGUMENTS` references completed checkpoint** → agent reports, suggest
  /buildpath:review or /buildpath:checkpoint (no arg).
- **No active memories** → agent emits a prompt with empty "What AI must
  know" and "What AI must not change" sections. That's fine — the first
  checkpoint may have no memories yet.
