# Buildpath Variant Picker

Four questions. Each answer narrows the set. The end of the 4th question
points to a single variant.

## Question 1: Have you started building?

- **Yes, I've been writing code** → next question
- **No, this is greenfield** → GREENFIELD
- **Yes, and v1 is shipped/live** → next question
- **Yes, but I want to change direction** → PIVOT

## Question 2: Is the current checkpoint moving?

- **Yes, making progress** → STARTED-BUILDING
- **No, AI keeps going in circles** → STUCK
- **N/A, this is the start of a v2 plan** → MVP-SHIPPED

## Question 3 (only if applicable): Are you extracting lessons before planning v2?

- **Yes, I want to capture what we learned first** → POSTMORTEM
- **No, just plan v2** → MVP-SHIPPED

## Question 4: Is this for a handoff?

- **Yes, I'm bringing someone in or handing off the project** → HANDOFF
- **No, I'm continuing to work on it myself** → (use the answer from the earlier questions)

## The 7 variants and when each applies

| Variant | Use when |
|---------|----------|
| `started-building` | Existing project, partial state, making progress |
| `greenfield` | New project, haven't started, need to scope MVP |
| `mvp-shipped` | v1 is live, planning v2 / next major phase |
| `stuck` | Current checkpoint isn't moving, AI loops |
| `pivot` | Direction changed (tech, scope, audience) |
| `postmortem` | v1 shipped, want to extract lessons into memory before v2 |
| `handoff` | Bringing in a collaborator, producing onboarding doc |

## Why these are distinct (not just "audit again")

Each variant emits a structurally different output per the §A table:

- `started-building` and `mvp-shipped` and `greenfield` and `pivot` emit a
  Build Path.
- `stuck` does NOT (diagnosis only).
- `postmortem` does NOT (memories only).
- `handoff` does NOT (onboarding doc only).

The variant's job is to give the auditor the right lens, not just to
relabel the same audit. Picking `stuck` when you actually want a fresh
Build Path gives you a diagnosis with no path forward; picking
`started-building` when you're really doing a postmortem gives you phases
for a project that should be reflecting instead.

## Phrasing the questions to the user

Ask each question verbatim, in order. The branching in the picker is
deliberate — only ask Question 2 if Question 1 said "yes, I've been
writing code" or "yes, v1 is shipped." Only ask Question 3 if the user
chose the v2-planning branch. Only ask Question 4 at the end (it's
orthogonal to the rest). Use the project's own vocabulary back to the
user — if they called it a "side project," don't say "MVP."
