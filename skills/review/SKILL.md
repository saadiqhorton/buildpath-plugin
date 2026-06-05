---
name: buildpath:review
description: Review a pasted AI response. Parses it into proposals queued in .buildpath/inbox.md, then presents each to the user for approve/edit/reject.
allowed-tools: [Read, Bash, Write, Task, AskUserQuestion]
requires: [init]
---

<objective>
Review a pasted AI response against the current buildpath state.

**Reads:**
- The user's pasted AI response (via $ARGUMENTS or via interactive paste)
- `.buildpath/build-path.yaml` — for context
- `.buildpath/memories/*.md` — for duplicate detection
- `.buildpath/inbox.md` — current pending proposals

**Creates (in the inbox, after human approval):**
- Appends the reviewer's proposals to `.buildpath/inbox.md` as a new H2 entry
- For each approved proposal: writes the corresponding memory file to `.buildpath/memories/`
- For each rejected proposal: marks it `[rejected]` in inbox.md
- For each edited proposal: writes the user's modified version with `[edited]`
</objective>

<execution_context>
@~/.claude/plugins/buildpath/agents/buildpath-reviewer.md
@~/.claude/plugins/buildpath/schema/memory.schema.json
@~/.claude/plugins/buildpath/scripts/validate-state.sh
</execution_context>

# buildpath:review

This skill is the **human-in-the-loop gate** between an AI response and any
buildpath state change. Nothing auto-saves. Every proposal the reviewer
emits must be approved, edited, or rejected by the user before it touches
disk. Per spec §4.3.3, this gate is the whole point of the skill — if you
ever feel the urge to "just go ahead and write the obvious ones," stop and
ask the user first.

## Tool semantics (per spec §4.3.5)

`allowed-tools: [Read, Bash, Write, Task, AskUserQuestion]` is an additive
allowlist — it auto-approves the listed tools without per-use prompts but
does NOT block other tools. The real safety boundary is the reviewer's own
`disallowedTools: Write, Edit, NotebookEdit` in its frontmatter (it
cannot write even if it wanted to). This skill uses `Write` for the
`inbox.md` append and the per-proposal memory files after approval.

`requires: [init]` is self-documentation. The runtime does not enforce it.
The actual prerequisite check is Step 1 below.

`Task` is the canonical subagent-spawning tool — used in Step 3 to invoke
`buildpath-reviewer`.

## Step 1: Check prerequisite

Use `Bash` to test for `.buildpath/build-path.yaml`:

```bash
test -f .buildpath/build-path.yaml && echo "OK" || echo "MISSING"
```

- If `MISSING`: print `"Run /buildpath:init first to scaffold .buildpath/"`
  and stop. Do not invoke the reviewer.
- If `OK`: continue.

## Step 2: Get the pasted response

The user invoked `/buildpath:review` in one of two ways:

- `$ARGUMENTS` is non-empty — everything after `/buildpath:review ` is the
  pasted response. Use it as-is.
- `$ARGUMENTS` is empty — ask the user
  `"Paste the AI response to review:"` and use their next message as the
  pasted response.

If `.buildpath/inbox.md` does not yet exist, create it first with just the
H1 header:

```markdown
# BuildPath Inbox — <project name from build-path.yaml>
```

The project name comes from `.buildpath/build-path.yaml` (`project.name`).
A `Write` of this single-line file is the only pre-approval write this
skill does — it is just the inbox scaffold, with no proposals in it yet.

## Step 3: Invoke the reviewer

Use `Task` to spawn `buildpath-reviewer` as a subagent. Pass it:

- The pasted response text.
- The path to `.buildpath/` (so it can read state).

The reviewer has `disallowedTools: Write, Edit, NotebookEdit` and
`maxTurns: 15` in its frontmatter. It will read state internally and
return a markdown block containing one or more
`## <timestamp> — ...` entries with `### Proposal: ...` H3 blocks
inside. It does not write anything.

## Step 4: Write the reviewer's output to inbox.md

1. Generate a fresh ISO 8601 timestamp.
2. Take the reviewer's output, prepend a new H2 entry header (the
   reviewer may have produced several — one per checkpoint — keep them
   all):

   ```
   ## <timestamp> — Review of <source checkpoint> response
   Source checkpoint: <id from reviewer's output>
   ```
3. Append the whole block to `.buildpath/inbox.md` using `Write` (re-read
   the file first, then write the old content + new block).
4. **Do not run `validate-state.sh` on inbox.md yet.** Status markers
   like `[pending]` are valid, but the schema validator expects each
   proposal to have a real status. Validate once at the end, after all
   proposals are processed (Step 6).

## Step 5: Walk through each proposal with the user

Parse the just-appended H2 entry into a list of H3 proposals. For each
proposal, use `AskUserQuestion` with the options:

- **Approve** — write the memory file (or apply the Build Path update).
  Replace the trailing `[pending]` with `[approved]` in inbox.md. Then
  run `scripts/validate-state.sh` on the new file to confirm it parses
  against `memory.schema.json`.
- **Edit** — ask the user for the modified title and details. Write the
  memory file with the user's version, replace `[pending]` with
  `[edited]`, and validate.
- **Reject** — replace `[pending]` with `[rejected]` in inbox.md. Do
  not write a memory file.

**Build Path update proposals** (per spec §4.7 failure path): the user is
approving a *change to `.buildpath/build-path.yaml`*. Apply with `Edit`,
then run `validate-state.sh` on the YAML. If validation fails, **leave
the file in place** (do not auto-revert), surface the validator's error
to the user, and suggest `git checkout -- .buildpath/build-path.yaml`
as the manual rollback path. The file is git-tracked, so the user can
revert.

## Step 6: Final validate

After all proposals are processed, run `validate-state.sh` on the full
state:

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/validate-state.sh .buildpath/inbox.md
${CLAUDE_PLUGIN_ROOT}/scripts/validate-state.sh .buildpath/build-path.yaml
for f in .buildpath/memories/*.md; do
  ${CLAUDE_PLUGIN_ROOT}/scripts/validate-state.sh "$f"
done
```

Print a summary line at the end:

```
<N> approved, <M> edited, <K> rejected
```

Where `<N>`, `<M>`, `<K>` are counts from Step 5.

## Edge cases

- **Reviewer emits zero proposals** → the H2 entry will already have
  body `"No proposals identified in this response."` (per the
  reviewer's contract). Ask the user
  `"Was the response useful? (y/n)"` to record a lesson memory
  manually — if yes, prompt for the lesson text and write it as a
  normal approved proposal.
- **Validation fails on a new memory file** → per spec §4.7, **leave
  the file in place**, surface the validator's diff to the user, and
  suggest `git checkout -- <file>` to roll back. The file is
  git-tracked; the user decides whether to fix, revert, or re-review.
- **User pastes a response while no checkpoint is `current`**
  (e.g., project is `status: complete`) → warn the user, then ask
  whether they want to (a) review the response anyway for lessons
  learned, or (b) abort. Do not silently continue.

**The human-in-the-loop gate is the whole point of this skill. Nothing
auto-saves.**
