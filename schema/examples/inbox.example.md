# BuildPath Inbox — ResQ AI Rescue Agent

## 2026-06-02T15:45:00Z — Review of checkpoint 1.1 response

### Proposal: principle — Preserve 6-section report contract
**Source:** AI response to checkpoint 1.1
**Suggested details:** The report format (What This Is / What Works / What's
Broken / What to Delete / What to Build Next / Shortest Path to Shipping) is
the product contract. Changing section order or count is a breaking change
to the tool's primary output.

[pending]

### Proposal: do-not-build — Hardcoding Anthropic as sole LLM provider
**Source:** AI response to checkpoint 1.1
**Suggested details:** Do not add Anthropic-specific logic anywhere in the
codebase outside the providers/anthropic/ module. All LLM interactions
must go through `createLLMStream()` to keep the agent portable across
vendors.

[pending]
