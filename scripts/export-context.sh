#!/usr/bin/env bash
# export-context.sh — deterministic oracle for the context-exporter agent.
#
# Reads `.buildpath/build-path.yaml` + `.buildpath/memories/*.md` +
# `.buildpath/inbox.md` and emits a single self-contained markdown document.
#
# Same input -> same output bytes. This is the property spec §4.7 names:
# the script and the buildpath-context-exporter agent must agree on format,
# byte-for-byte.
#
# Usage:
#   export-context.sh <build-path.yaml> <output.md>
#   export-context.sh --stdout <build-path.yaml>
#   export-context.sh --force <build-path.yaml> <output.md>

set -euo pipefail

force=false
stdout=false
positional=()
for arg in "$@"; do
  case "$arg" in
    --force) force=true ;;
    --stdout) stdout=true ;;
    --help|-h) sed -n '2,14p' "$0"; exit 0 ;;
    *) positional+=("$arg") ;;
  esac
done

[[ ${#positional[@]} -ge 1 ]] || { echo "export-context: usage: $0 [--stdout] [--force] <build-path.yaml> [<output.md>|-]" >&2; exit 1; }

input="${positional[0]}"
output="${positional[1]:-}"
[[ -f "$input" ]] || { echo "export-context: input not found: $input" >&2; exit 1; }

if [[ "$stdout" == true || "$output" == "-" ]]; then stdout=true; output=""; fi
if [[ "$stdout" == false ]]; then
  [[ -n "$output" ]] || { echo "export-context: output path required unless --stdout" >&2; exit 1; }
  if [[ -e "$output" && "$force" == false ]]; then
    echo "export-context: output exists: $output (use --force)" >&2; exit 1
  fi
fi

input_dir=$(cd "$(dirname "$input")" && pwd)
export BUILDPATH_INPUT="$input"
export BUILDPATH_MEMORIES_DIR="$input_dir/memories"
export BUILDPATH_INBOX_FILE="$input_dir/inbox.md"

# Derive export timestamp from the max mtime of all input files.
# This is what makes the export byte-identical: same state -> same timestamp.
ts_file=$(mktemp)
echo "0" > "$ts_file"
for f in "$input" "$BUILDPATH_INBOX_FILE" "$input_dir/memories"/*.md; do
  [[ -e "$f" ]] || continue
  mt=$(stat -c %Y "$f" 2>/dev/null || stat -f %m "$f" 2>/dev/null || echo 0)
  [[ "$mt" -gt "$(cat "$ts_file")" ]] && echo "$mt" > "$ts_file"
done
max_mt=$(cat "$ts_file")
rm -f "$ts_file"
export BUILDPATH_MAX_MTIME="$max_mt"

output_md=$(python3 <<'PYEOF'
import os, sys
from datetime import datetime, timezone
import yaml

I, M, B = (os.environ[k] for k in ("BUILDPATH_INPUT","BUILDPATH_MEMORIES_DIR","BUILDPATH_INBOX_FILE"))

def trunc(t, n=200):
    t = " ".join((t or "").strip().split())
    return t if len(t) <= n else t[:n].rsplit(" ", 1)[0] + "..."

def parse_mem(p):
    raw = open(p, encoding="utf-8").read()
    if not raw.startswith("---"): return None
    end = raw.find("\n---", 3)
    if end == -1: return None
    return {"fm": yaml.safe_load(raw[3:end]), "body": raw[end+4:].lstrip("\n")}

bp = yaml.safe_load(open(I, encoding="utf-8"))
proj, phases, status, cur = bp["project"], bp.get("phases") or [], bp.get("status","active"), bp.get("current") or {}
# Derive export timestamp from max mtime of all input files (byte-identical reproducibility)
now = datetime.fromtimestamp(int(os.environ["BUILDPATH_MAX_MTIME"]), tz=timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

mems = [m for n in sorted(os.listdir(M)) if n.endswith(".md") and (m := parse_mem(os.path.join(M, n)))]
ord_ = ["principle","do-not-build","decision","risk","lesson"]
mems.sort(key=lambda m: (ord_.index(m["fm"].get("intent","")) if m["fm"].get("intent","") in ord_ else 99, m["fm"].get("title","")))
act = [m for m in mems if m["fm"].get("status")=="active"]
arc = [m for m in mems if m["fm"].get("status")=="archived"]
rsk = [m for m in mems if m["fm"].get("intent")=="risk"]

cp = phases[cur.get("phase_index",0)] if phases else {}
cc = (cp.get("checkpoints") or [{}])[cur.get("checkpoint_index",0)] if cp else {}
cid = cc.get("id","?")

def phase_block(i, ph):
    lines = [f"### Phase {i}: {ph.get('title','')}", "", ph.get("description",""), ""]
    for c in ph.get("checkpoints") or []:
        st = c.get("status","pending")
        mark = {"complete":"[x]","current":"[>]"}.get(st, "[ ]")
        tail = f" (complete, {c.get('completed_at','')})" if st=="complete" else f" (current)" if st=="current" else " (pending)"
        head = f"- {mark} **{c.get('id','')} {c.get('title','')}**"
        lines.append(f"{head} — {c.get('description','')}{tail}" if c.get("description") else f"{head}{tail}")
    return "\n".join(lines)

def mem_block(m):
    fm = m["fm"]
    tags = fm.get("tags") or []
    return f"### {fm.get('intent','')}: {fm.get('title','')}\n\n- **Created:** {fm.get('created_at','')}\n- **Tags:** {', '.join(tags) if tags else 'none'}\n- **Source:** {fm.get('source','')}\n\n{m['body'].rstrip()}"

phases_md = "\n\n".join(phase_block(i, p) for i, p in enumerate(phases, 1)) if phases else "No phases defined."
act_md = "\n\n".join(mem_block(m) for m in act) if act else "No memories yet."
if arc and act: act_md += "\n\n" + "\n".join(f"- *(archived) {m['fm'].get('intent','')}: {m['fm'].get('title','')}*" for m in arc)
elif arc: act_md = "\n".join(f"- *(archived) {m['fm'].get('intent','')}: {m['fm'].get('title','')}*" for m in arc)
inbox_md = open(B, encoding="utf-8").read().rstrip() if os.path.isfile(B) else "No inbox file."
risks_md = "\n".join(f"- **{m['fm'].get('title','')}**: {trunc(m['body'])}" for m in rsk) if rsk else "No risks tracked."

out = f"""# Buildpath Context Export — {proj['name']}

Exported: {now}
Source: {I}
Memories: {len(act)} active, {len(arc)} archived

## Project Summary

{proj.get('summary','')}

## Status

{status} — current pointer: phase {cur.get('phase_index',0) + 1}, checkpoint {cid}

## Phases

{phases_md}

## Active Memories

{act_md}

## Inbox

{inbox_md}

## Risks

{risks_md}
"""
sys.stdout.write(out)
PYEOF
)

if [[ "$stdout" == true ]]; then
  printf '%s' "$output_md"
else
  printf '%s' "$output_md" > "$output"
  echo "export-context: wrote $(printf '%s' "$output_md" | wc -l) lines to $output" >&2
fi
