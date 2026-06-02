# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Initial plugin scaffold: manifest, four agents, five skills, seven variant prompts, top-level schema cluster, three scripts, hooks, tests
- See `SPEC.md` for the full design

### Research-driven amendments
- §4.3: SKILL.md body structure (GSD-style `<objective>` + `<execution_context>` blocks)
- §4.3: `requires:` frontmatter on dependent skills (init is entry point, others require `[init]`)
- §4.2.1: Worktree isolation fallback promoted to the auditor agent's body
- §14: New "Amendments Based on Plugin Research" section comparing buildpath to GSD, gstack, and the official frontend-design plugin


[Unreleased]: https://github.com/saadiqhorton/buildpath-plugin
