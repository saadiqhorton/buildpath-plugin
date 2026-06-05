# buildpath

A guided AI build workflow for Claude Code. Pick a variant, audit a repo, get a focused prompt for the current checkpoint, paste the AI response back, review it into durable memory, advance the pointer. All project state lives on disk in `.buildpath/` and is git-trackable, so the workflow survives context loss, branch changes, and weeks-long gaps between sessions. Built for solo local-first use as a free, plugin-based replacement for the AIAnchor SaaS workflow.

## Install

**Marketplace (preferred):**

```
/plugin marketplace add saadiqhorton/buildpath-plugin
/plugin install buildpath
```

**Dev (for plugin development):**

```
git clone https://github.com/saadiqhorton/buildpath-plugin.git
claude --plugin-dir /path/to/buildpath-plugin
```

## First-run quickstart

```
cd ~/your-project
/buildpath:init
/buildpath:checkpoint
```

That is the loop. After `/buildpath:checkpoint`, copy the prompt into any AI tool you already use (Claude Code, Cursor, Codex, ChatGPT, local Ollama, etc.), then come back and run `/buildpath:review` with the response.

## The loop

1. `/buildpath:init` — audit the repo, scaffold `.buildpath/`
2. `/buildpath:checkpoint` — get the focused prompt for the current checkpoint
3. *Run that prompt in your AI tool of choice*
4. `/buildpath:review` — paste the response, get proposals, approve / edit / reject
5. `/buildpath:advance` — mark the checkpoint complete, advance the pointer
6. Repeat from step 2 until the Build Path is done

Side-quests:

- `/buildpath:export` — consolidate state into a self-contained `CLAUDE.md` for handoff or for the next AI tool session to read
- `/buildpath:advance` with the **skip** option — checkpoint didn't actually complete; record the reason as a lesson that lands in the inbox

## The 7 variants

The variant is the lens the auditor uses. Different variants produce structurally distinct outputs (see SPEC §A) — `stuck`, `postmortem`, and `handoff` do not emit a Build Path at all.

| Variant           | Use when                                                          |
|-------------------|-------------------------------------------------------------------|
| `started-building`| Existing project, partial state, making progress                  |
| `greenfield`      | New project, need to scope the MVP                                |
| `mvp-shipped`     | v1 is live, planning v2                                           |
| `stuck`           | Current checkpoint isn't moving, the AI is looping                |
| `pivot`           | Direction changed, need to rewrite the plan                       |
| `postmortem`      | Extract lessons before v2 (no Build Path output)                  |
| `handoff`         | Onboarding a collaborator (no Build Path output)                  |

The variant's job is to give the auditor the right lens — not to relabel the same audit.

## What `/buildpath:init` creates

```
your-project/
└── .buildpath/
    ├── build-path.yaml     # phases, checkpoints, current pointer
    ├── memories/            # one .md per memory, frontmatter + body
    │   ├── 001-discovery-before-llm.md
    │   ├── 002-dont-hardcode-anthropic.md
    │   └── ...
    └── inbox.md             # pending + processed review proposals
```

`build-path.yaml` is the canonical state. `memories/` is the durable knowledge, one file per memory with YAML frontmatter. `inbox.md` is the proposal queue produced by `/buildpath:review`. Everything is git-trackable — diff, rollback, branch.

## What's in the plugin

**4 agents** (in `agents/`):

- `buildpath-auditor` — runs the chosen variant prompt, returns structured output. `disallowedTools: Write, Edit, NotebookEdit` is enforced at the runtime level, so the auditor literally cannot modify your repo.
- `buildpath-checkpoint-runner` — composes the focused prompt for the current checkpoint.
- `buildpath-reviewer` — parses a pasted AI response into inbox proposals.
- `buildpath-context-exporter` — renders state into a self-contained `CLAUDE.md`.

**5 skills** (in `skills/<name>/SKILL.md`):

- `buildpath:init` — entry point, no prerequisites
- `buildpath:checkpoint` — get the prompt for the current checkpoint
- `buildpath:review` — turn a pasted AI response into inbox proposals
- `buildpath:advance` — mark a checkpoint complete (or skipped) and move on
- `buildpath:export` — refresh `CLAUDE.md` from current state

**1 hook** (in `hooks/hooks.json`):

- `PreToolUse` on `Bash` runs `block-destructive.sh` — exits 2 to block `git push --force` / `git push -f`, `git reset --hard`, `rm -rf ~` / `rm -rf /`, `npm publish` / `pnpm publish`, `DROP TABLE` / `DROP DATABASE` / `DROP INDEX` / `DROP SCHEMA`, and the classic `:(){:|:&};:` fork bomb. Normal `rm -rf build/` and `rm -rf node_modules/` are intentionally not blocked.
- `PostToolUse` on `Write | Edit | MultiEdit` runs `validate-state.sh` against any write to `.buildpath/`, surfacing schema errors immediately.

## Why this exists

Most AI build workflows lose context on every session. Buildpath externalizes the build plan to disk so it survives context loss. The Build Path is the plan. The memories are the learnings. The inbox is the proposal queue. The state is git-tracked, so you can diff, rollback, and branch. Use it for long-running projects, side projects you pick up intermittently, or as a way to onboard a collaborator without losing your train of thought.

## Testing

There is no synthetic test suite. Buildpath is verified by running it on real projects (e.g. `~/resq`, the NBA stats predictor, or any other repo the maintainer is actively working on). The first run of `/buildpath:init` on a real project is the integration test — it exercises the skill-to-agent handoff, the auditor's `disallowedTools` write-block, the YAML/memory/inbox writers, and the validator in one pass. The `/buildpath:export` determinism check (success criterion #6) is a two-line `diff` between consecutive runs. The hook pattern list is verified by deliberately invoking one of the blocked commands.

## Spec

Full design rationale, including the load-bearing §A (variant output contract) and the §4.3 skill-by-skill flow, is in [`SPEC.md`](SPEC.md).
