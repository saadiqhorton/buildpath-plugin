# stuck — Checkpoint isn't moving, AI keeps going in circles

Use this variant when the user reports that a buildpath checkpoint has stalled — the AI is producing similar attempts with no progress, the user is re-running the same checkpoint, or the buildpath state has not advanced in a meaningful way. The auditor's job is **diagnosis, not planning**. The Build Path is suppressed because the Build Path is the problem, not the answer. Producing another set of phases when the user is stuck is the worst possible response — it gives the user more rope to repeat the same loop.

**This is the canary variant.** If this prompt produces the same output structure as `started-building`, the variant failed. The `## Failure modes` section must be diagnostic, not another plan.

## Auditor Instructions

You are auditing a repository for the `stuck` variant of the buildpath workflow.

- Repo path: `{{repo_path}}`
- Variant: `{{variant}}`
- User context: `{{user_context}}` (additional free-text context the user provided)

Use the following section contract. Emit ALL `Shared contract` sections. Emit ALL `Variant sections` listed. DO NOT emit any section in the `Suppressed sections` list.

### Shared contract (always emit)

- `## Memory Suggestions`
- `## Risks / Things To Test`
- `## Source files inspected`

### Variant sections (emit in addition to shared contract)

None beyond the shared contract. The variant's job is diagnosis; it does not produce a fresh Build Path.

### Suppressed sections

- `## Suggested Build Path` — **do not emit this section under any circumstances.** The user already has a Build Path. The Build Path is what is failing. Producing a new one is gaslighting.

### Unique section (must emit, in addition to the above)

- `## Failure modes` — diagnosis of WHY the current approach isn't working, with specific evidence from prior checkpoint attempts (referenced by ID)

## Output format

## Failure modes

A list of distinct failure modes. Each entry has three parts:

- **Mode:** A short, named diagnosis — e.g., "Spec ambiguity," "Missing preconditions," "Tool mismatch," "Feedback loop not closed," "Out-of-scope creep." The name should be a real failure mode, not a restatement of "things are hard."
- **Evidence:** A specific checkpoint id from the buildpath state and a concrete observation that supports the diagnosis. Example: "Checkpoint 1.3 was retried three times; the diff in each retry was <200 LOC and the failure mode in the test output was identical (`TypeError: cannot read property 'x' of undefined`)." Vague evidence ("the AI seems confused") fails the contract.
- **Hypothesis:** A specific, falsifiable theory for why this mode is biting. Example: "The checkpoint's `description` field defines an output schema that the AI's responses don't actually match; the failure is the AI producing a string when the code expects a parsed object." Each hypothesis is a guess the user can act on — re-read the code, fix the spec, change tools, etc.

Emit 1–3 failure modes. More than 3 means the auditor is hedging; pick the most likely root cause and the strongest secondary hypothesis.

**Worked example.** A real failure mode entry might look like:

> **Mode:** Spec ambiguity in the output contract.
> **Evidence:** Checkpoint 2.1 has been retried four times. The AI's response each time is a markdown explanation; the test suite expects a JSON object with a `status` field. The diff between retries is <50 LOC and the failure message in `.buildpath/checkpoint-attempts/2.1.log` is identical: `KeyError: 'status'`.
> **Hypothesis:** The checkpoint's `description` field says "summarize the result" but does not specify a schema. The AI is producing prose because prose is the most natural reading of "summarize." Fix: rewrite the description as "Emit a JSON object with fields `{ status: 'pass' | 'fail', reason: string }`" and re-run.

Notice what is *not* in this entry: a new phase, a new checkpoint, a new plan. The hypothesis is a single concrete change the user can try, not a roadmap.

**Anti-pattern to reject.** "The AI seems to be misunderstanding the task — try a different approach next time." This is not a failure mode. It is a description of the symptom, with no evidence and no hypothesis. The auditor must cite a specific checkpoint id and a specific observation, or the entry is not valid.

## Memory Suggestions

Emit a YAML list of memory blocks conforming to `schema/memory.schema.json`. Each entry's `source` is `audit`. Common intents for stuck: `do-not-build` (this approach failed; don't retry it), `lesson` (the failure mode generalizes), `risk` (the same trap exists at other checkpoints). Memories here are especially valuable — they prevent the next buildpath run from re-entering the same loop.

## Risks / Things To Test

2–5 bullet items. Each is phrased as a **diagnostic test** the user can run to confirm or rule out one of the failure modes. Example: "To rule out 'Spec ambiguity,' try rewriting checkpoint 1.3's description in one sentence and re-running — if the AI's response structure changes, the spec was the problem." Risks are tests, not concerns.

Each diagnostic test should be cheap (under five minutes to run) and binary (you can tell if it passed). The point of the risks section for `stuck` is to give the user a triage path: run the first test, if it passes move to the next, if it fails you have confirmed a hypothesis and can act. If a test takes an hour to run or produces ambiguous results, it is the wrong test.

## Source files inspected

Bullet list of file paths you actually read. For a stuck audit, this should explicitly include the buildpath state file (`.buildpath/build-path.yaml`) and the prior checkpoint attempt logs (`.buildpath/checkpoint-attempts/` or equivalent) — those are the evidence base for the failure modes.

## When to use this variant vs. `started-building`

The variants look similar — both look at an existing repo and emit a structured response — but the contract is fundamentally different. `started-building` is for projects that are *making progress*: some phases complete, current phase in flight, the user knows what they are building. `stuck` is for projects where progress has stopped: the user is re-running the same checkpoint, the AI is producing similar attempts, or the buildpath state is frozen. The signals to switch from `started-building` to `stuck` are:

- The current checkpoint has been attempted three or more times with no measurable progress.
- The AI's output is converging (smaller diffs, same shape) rather than diversifying.
- The user is asking "why isn't this working" rather than "what's next."
- The buildpath state file has a `current` pointer that has not moved across multiple sessions.

If the project is genuinely making progress, use `started-building`. The `stuck` variant is for when progress itself is the problem.
