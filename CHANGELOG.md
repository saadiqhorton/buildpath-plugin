# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Initial plugin scaffold: manifest, marketplace, four agents, five skills, seven variant prompts, top-level schema cluster, three scripts, hooks, tests
- `.claude-plugin/marketplace.json` — required for `/plugin marketplace add` install path
- `.claude-plugin/plugin.json` — plugin manifest
- See `SPEC.md` for the full design

### Research-driven amendments
- §4.3: SKILL.md body structure (GSD-style `<objective>` + `<execution_context>` blocks)
- §4.3: `requires:` frontmatter — documented as self-documentation, not a runtime constraint (verified against the official Claude Code agent frontmatter field list; `requires` is a GSD convention)
- §4.3: `allowed-tools` in skill frontmatter — documented as additive allowlist, not a safety boundary (verified against GitHub issue #37683, closed as not planned, May 2026)
- §4.3: Subagent-spawning tool corrected from `Agent` to `Task`
- §4.2.1: Worktree isolation fallback promoted to the auditor agent's body
- §4.5: Inbox schema heading-level contract made explicit (H1 file, H2 entry, H3 proposal)
- §A: Per-variant "Always emits" column clarified to list sections *beyond* the shared contract; `pivot` and `postmortem` redundancy removed
- §9: Pre-build smoke-test gate for the `disallowedTools` differentiator — **removed**; the runtime verification is covered by `test-auditor.sh` (success criterion #3), and the handoff verification is covered by the first real run on `~/resq` (success criterion #4). Synthetic pre-build gates for documented-to-work behavior are unnecessary ceremony.
- §9: File count corrected to 36 (35 plugin files + marketplace.json)
- §10: Success criteria renumbered; added marketplace install (#1) and handoff-in-subagent verification (#4)
- §14: New "Amendments Based on Plugin Research" section comparing buildpath to GSD, gstack, and the official frontend-design plugin

### Verified-against-source
The spec's load-bearing technical claims were verified against the official Claude Code docs (code.claude.com/docs/en/plugins, /plugins-reference, /hooks, /plugin-marketplaces) and the actual source of GSD (glittercowboy/get-shit-done) and the official frontend-design plugin (anthropics/claude-code). The `disallowedTools` runtime enforcement is covered by `test-auditor.sh`; the skill-to-agent handoff is covered by the first real run of `/buildpath:init` on `~/resq`.


[Unreleased]: https://github.com/saadiqhorton/buildpath-plugin
