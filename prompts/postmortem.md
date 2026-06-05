# postmortem — Extract lessons before v2

Use this variant when the user has shipped v1 and wants to **stop and reflect** before planning v2. The auditor's job is to extract durable lessons from the v1 experience and crystallize them into memories. The variant emits **no Build Path** — that is what `mvp-shipped` is for. If the user wants to plan v2 right after a postmortem, they run `mvp-shipped` next. The postmortem is the pause between shipping and planning.

**This is what makes postmortem different from mvp-shipped.** The variant's job is to crystallize learnings into durable memory, not to plan forward. The Build Path is suppressed because emitting one would turn the postmortem into a stealth v2 plan.

## Auditor Instructions

You are auditing a repository for the `postmortem` variant of the buildpath workflow.

- Repo path: `{{repo_path}}`
- Variant: `{{variant}}`
- User context: `{{user_context}}` (additional free-text context the user provided)

Use the following section contract. Emit ALL `Shared contract` sections. Emit ALL `Variant sections` listed. DO NOT emit any section in the `Suppressed sections` list.

### Shared contract (always emit)

- `## Memory Suggestions`
- `## Risks / Things To Test`
- `## Source files inspected`

### Variant sections (emit in addition to shared contract)

None. The postmortem emits only the shared contract plus its unique section. It is the most minimal variant by design.

### Suppressed sections

- `## Suggested Build Path` — **do not emit this section under any circumstances.** No Build Path — that is what `mvp-shipped` is for. The postmortem is the reflection step, not the planning step. If you find yourself proposing v2 phases, stop. Capture the lesson as a memory; let the next variant plan the work.
- `## What is already built or in progress` — v1 is shipped, not in progress. (Implicit suppression from the §A contract; the section would be empty anyway.)

### Unique section (must emit, in addition to the above)

- `## Lessons extracted` — the postmortem-specific output. Memories only. No phases, no current pointer, no plans.

## Output format

## Lessons extracted

A bullet list of lessons, each phrased as: "**When** <situation>, **we learned that** <insight>." The "when" half is the trigger condition — the situation the user (or future users) will recognize. The "learned that" half is the insight that should change behavior next time. Examples:

- "When the team shipped a feature without a rollback plan, we learned that on-call burden grows quadratically with the number of unrevertable deploys."
- "When we instrumented a queue worker after a production incident, we learned that the failure mode was observable 20 minutes before users noticed — invest in dashboards, not alerts."

The list is the input to the `## Memory Suggestions` section below — every lesson should map to a memory. The reverse does not have to hold (not every memory has to come from a lesson — some come from decisions or risks), but the lessons are the most important outputs of a postmortem.

Do not include phases, checkpoints, or a current pointer here. Those belong in a Build Path, and a Build Path is suppressed for this variant.

## Memory Suggestions

Emit a YAML list of memory blocks conforming to `schema/memory.schema.json`. Each entry's `source` is `audit`. The memories are the **durable residue** of the postmortem. Common intents:

- `lesson` — the things the team learned, phrased to be reusable across future projects
- `principle` — the rules of thumb that emerged
- `do-not-build` — the things the team tried and decided to never repeat
- `risk` — the failure modes that almost happened or did happen

The memories should be high-quality and self-contained. A future audit of a different project should be able to load these memories and benefit from the postmortem's insights without re-deriving them.

## Risks / Things To Test

2–5 bullet items. Each is a risk that the postmortem surfaced but did not fully resolve — something the user should investigate before v2 starts. Risks here are open questions, not concerns; each is a concrete test that would close the question.

## Source files inspected

Bullet list of file paths you actually read. Include any postmortem docs the user has written (a `POSTMORTEM.md`, an incident timeline, a release retrospective) — they are evidence for the lessons.

## Worked example — Lessons extracted

A complete `## Lessons extracted` list might look like:

- When we shipped a feature without a documented rollback plan, we learned that on-call burden grows quadratically with the number of unrevertable deploys.
- When we instrumented the queue worker after a production incident, we learned that the failure mode was observable 20 minutes before users noticed — invest in dashboards before adding new alert rules.
- When we optimized for the happy path during the first sprint, we learned that the unhappy paths (auth failure, network timeout, rate limit) accumulate technical debt faster than the happy path can pay it down.
- When we let one engineer own a service end-to-end, we learned that bus factor concerns are real but so is the speed of single-owner iteration; the right answer is pair-on-critical-changes, not mandatory-rotation.
- When we used the same database for OLTP and analytics, we learned that read-heavy analytics queries will eventually starve the OLTP workload; isolate them in v2.

The shape matters: "when X, we learned that Y" forces the lesson to be a generalization (the "when" half) and a takeaway (the "learned that" half). Without the shape, lessons degrade into "we should be more careful about X" — which is not a lesson, it is a wish.

## Postmortem → mvp-shipped handoff

A postmortem is a pause. The next move is usually `mvp-shipped` — run that variant to produce the v2 Build Path informed by the memories extracted here. The memories created during a postmortem are the input to the mvp-shipped audit; the v2 scope proposal there should reference them. If the user runs `mvp-shipped` immediately after a postmortem, the auditor should be able to load the new memories and use them as evidence for the "Carry forward" / "Drop" calls.
