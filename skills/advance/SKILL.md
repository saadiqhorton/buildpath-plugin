---
name: buildpath:advance
description: Mark the current checkpoint complete and advance the pointer. Sets the human-in-the-loop gate between /buildpath:checkpoint and /buildpath:review.
allowed-tools: [Read, Bash, Edit, Task, AskUserQuestion]
requires: [init]
---

<objective>
Mark the current checkpoint complete and advance the pointer.

**Reads:**
- `.buildpath/build-path.yaml` — to find and update the current checkpoint
- `.buildpath/memories/*.md` — to check for memory suggestions tied to this checkpoint

**Mutates:**
- `.buildpath/build-path.yaml` — sets the current checkpoint's status to `complete`, sets its `completed_at` timestamp, advances the pointer to the next pending checkpoint (or marks the project complete)
</objective>

<execution_context>
@~/.claude/plugins/buildpath/schema/build-path.schema.json
@~/.claude/plugins/buildpath/scripts/validate-state.sh
</execution_context>

# buildpath:advance

This skill is the **only** place the Build Path pointer advances. Per spec §4.3.5, neither the checkpoint runner, the reviewer, nor the auditor moves the pointer — the user does, by confirming here. The checkpoint runner emits a prompt; the reviewer emits inbox proposals. Neither of them writes to `build-path.yaml`. This skill does, and only after a human confirmation.

## Tool semantics (per spec §4.3.5)

`allowed-tools: [Read, Bash, Edit, Task, AskUserQuestion]` is an additive allowlist — it auto-approves the listed tools without per-use prompts but does NOT block others. This skill uses `Edit` (not `Write`) to mutate `build-path.yaml` — the change is a targeted string substitution on a specific checkpoint block, not a full rewrite. `Write` is only used if the user picks skip-checkpoint and we need to append to `.buildpath/inbox.md`.

`requires: [init]` is self-documentation. The runtime does not parse or enforce it. The actual prerequisite check is Step 1 below.

`Task` is the canonical subagent-spawning tool (per spec §4.3.5). This skill does not spawn a subagent — the work is direct read/edit/validate.

## Step 1: Check prerequisite

Use `Bash` to test for `.buildpath/build-path.yaml`:

```bash
test -f .buildpath/build-path.yaml && echo "OK" || echo "MISSING"
```

- If `MISSING`: print `"Run /buildpath:init first to scaffold .buildpath/"` and stop. Do not proceed.
- If `OK`: continue to Step 2.

## Step 2: Read state and find the current pointer

Use `Read` on `.buildpath/build-path.yaml` and parse the YAML. Locate:

- `current.phase_index` (integer)
- `current.checkpoint_index` (integer)
- `status` (top-level: `active` or `complete`)
- The active phase: `phases[current.phase_index]`
- The active checkpoint: `phases[current.phase_index].checkpoints[current.checkpoint_index]`
- The checkpoint's `id` (e.g., `"1.2"`) and `title`

**If top-level `status` is already `complete`:** print

```
Project is already marked complete. Run /buildpath:init to re-derive a new Build Path, or /buildpath:export to capture the final state.
```

and stop. The pointer does not move; the project is done.

**If no checkpoint has `status: current`** (e.g., the file was hand-edited into a bad state): this is an invariant violation. Stop, surface the issue, and suggest re-running `/buildpath:init`. Do not try to fix it from this skill — a broken pointer is a state-level problem, not an advance problem.

## Step 3: Confirm with the user (the human-in-the-loop gate)

This is the gate. Without the user's confirmation, the pointer does not move.

Use `AskUserQuestion`:

- Question: `"Did you complete checkpoint <X.Y> (<title>)?"`
- Header: `"Advance?"`
- Options:
  - **Yes, advance** — set `status: complete`, `completed_at: <now>`, advance the pointer.
  - **Skip-checkpoint** — set `status: complete`, `completed_at: <now>`, advance the pointer, AND append a memory suggestion to `.buildpath/inbox.md` (intent: lesson) titled `"Skipped checkpoint <X.Y>"` with body `"Checkpoint <X.Y> was skipped without completion. Reason: <user-supplied reason>"`. The user reviews it like any other inbox proposal.
  - **No, abort** — stop. Do not modify `build-path.yaml`.

If the user picks skip-checkpoint, after the file edit is applied, ask the user for the skip reason in the next message. If they don't supply one, record the reason as `"reason pending"` in the inbox entry and note that it gets resolved in the next review cycle.

## Step 4: Apply the change via `Edit`

Use `Edit` to modify `build-path.yaml` in place. The file is YAML, so `Edit` works as a string substitution on the checkpoint block. Find the active checkpoint's `status: current` (or `status: pending` if for some reason it was never flipped to current) and replace it with:

```yaml
status: complete
completed_at: "<ISO 8601 timestamp>"
```

Make the change **targeted** — match the specific checkpoint block by including its `id` and `title` in the `old_string`, not a global `status: current` replacement. Multiple `status: current` markers in a healthy file should only exist for one checkpoint (and its containing phase); do not assume that. Match the id.

Generate the `completed_at` timestamp with `Bash`:

```bash
date -u +"%Y-%m-%dT%H:%M:%SZ"
```

## Step 5: Advance the pointer (deterministic)

After the current checkpoint is marked complete, the pointer must move. Walk phases and checkpoints in order:

1. Starting at `phases[current.phase_index].checkpoints[current.checkpoint_index + 1]`, scan forward within the current phase for the first checkpoint with `status` not equal to `complete`.
2. If found in the same phase: update `current.checkpoint_index` to that index. Set the new checkpoint's `status: current`. The phase's `status` is already `current` — leave it.
3. If not found in the current phase: mark the current phase `status: complete` (since all its checkpoints are now `complete`). Then scan the next phases for the first phase with `status` not equal to `complete`. Within that phase, find the first checkpoint with `status` not equal to `complete`. Update both `current.phase_index` and `current.checkpoint_index`. Set the new phase's `status: current` and the new checkpoint's `status: current`.
4. If no such checkpoint exists anywhere (all checkpoints across all phases are `complete`): set top-level `status: complete`, set `project.completed_at: <now>`. Print `"All checkpoints complete. Project marked status: complete."`

Each pointer-advance edit is its own `Edit` call — one substitution per state change. Do not batch them.

## Step 6: Validate

Run the validator on the modified file:

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/validate-state.sh .buildpath/build-path.yaml
```

- **If validation passes:** print the success summary:
  - `"Checkpoint <X.Y> marked complete."`
  - `"Current pointer: phase <N>, checkpoint <A.B>"`
  - `"Next: run /buildpath:checkpoint to get the prompt for <A.B>"`
- **If validation fails:** per spec §4.7, **do NOT auto-revert.** Leave the file in place. Surface the validator's error to the user verbatim. Suggest `git checkout -- .buildpath/build-path.yaml` as the manual rollback path. Offer to either manually fix the YAML with another `Edit` (if the error is recoverable) or revert via git. The file is git-tracked — the user decides.

## Edge cases

- **No current pointer** (e.g., `current.phase_index` or `current.checkpoint_index` is `0` but no checkpoint has `status: current`): invariant violation. Stop, surface, suggest re-running `/buildpath:init`. Do not attempt a fix here.
- **Already-advanced state** (user runs `/buildpath:advance` twice in a row): the first call advances, the second call would advance *another* checkpoint the user didn't confirm. Detect by reading `phases[current.phase_index].checkpoints[current.checkpoint_index].completed_at` and comparing to the current time. If the prior advance was within the last few minutes, stop and ask the user `"It looks like you just advanced — did you mean to advance another checkpoint, or is this a duplicate invocation?"` Do not silently advance.
- **Skip-checkpoint with reason collection:** after applying the advance, append a new H2 entry to `.buildpath/inbox.md` (creating the file with just an H1 header first if it does not exist). The entry follows the §4.5 H2/H3 contract:
  - H2: `## <now> — Skipped checkpoint <X.Y>`
  - Body: `Source checkpoint: <X.Y>`
  - H3: `### Proposal: lesson — Skipped checkpoint <X.Y>`
  - Body: `**Source:** /buildpath:advance` and `**Suggested details:**` containing `"Checkpoint <X.Y> was skipped without completion. Reason: <user-supplied reason or 'reason pending'>"`.
  - Trailing status marker: `[pending]`.
  Then run `validate-state.sh` on `inbox.md` to confirm it parses.
- **Project complete:** step 5 handles it. After this state, `/buildpath:checkpoint` should error gracefully (the checkpoint skill should detect top-level `status: complete` and tell the user to either re-init or export).

## What this skill does NOT do

- It does NOT auto-advance based on a checkpoint being "done" in the AI's response. That is `/buildpath:review`'s job, and it only writes to the inbox.
- It does NOT delete checkpoints or phases. Removing a checkpoint is a Build Path restructure — that goes through `/buildpath:init` (re-derive) or a manual `Edit`.
- It does NOT move the pointer backward. To re-do a completed checkpoint, the user manually edits `build-path.yaml` (or re-inits).
