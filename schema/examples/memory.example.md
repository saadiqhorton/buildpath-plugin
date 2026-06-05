---
intent: principle
title: "Discovery before LLM"
tags: [architecture, performance]
status: active
created_at: "2026-06-02T14:30:00Z"
source: audit
---

Never make an LLM call without first running `gatherDiscovery()` to collect
project context. The discovery payload is the foundation of the efficiency
win. Skipping it causes the agent to need many more turns to reconstruct
what was already available locally.

---
intent: do-not-build
title: "Add Anthropic-specific SDK calls"
tags: [llm, vendor-lock-in]
status: active
created_at: "2026-06-02T14:35:00Z"
source: audit
reason: "All LLM interactions must go through createLLMStream() to preserve provider portability."
---

Do not import `@anthropic-ai/sdk` directly outside of the
`providers/anthropic/` module. Provider-specific code is contained so the
agent can swap backends without rewriting call sites.

---
intent: decision
title: "Schema validated by PostToolUse hook"
tags: [architecture, validation]
status: active
created_at: "2026-06-02T14:40:00Z"
source: manual
---

Validation runs in the PostToolUse hook on every Write/Edit against
`.buildpath/**`. The calling skill leaves the file in place on failure and
surfaces the error to the user — silent auto-delete is forbidden.

---
intent: risk
title: "Reviewer parser depends on H3 for proposals"
tags: [reviewer, parser]
status: active
created_at: "2026-06-02T14:45:00Z"
source: manual
reason: "If a contributor uses H2 for proposals the parser merges them into the entry header."
---

The reviewer's markdown parser targets `### Proposal: ...` (H3) as the
proposal boundary inside an inbox entry. Demoting proposals to H2 silently
breaks inbox parsing and corrupts downstream memory creation.

---
intent: lesson
title: "Sequence numbers stay stable on archive"
tags: [memories, numbering]
status: active
created_at: "2026-06-02T14:50:00Z"
source: review
---

Archiving a memory leaves a gap in `<NNN>-<slug>` numbering. The next new
memory takes `max(existing) + 1`. Stable on delete, monotonic on add.
