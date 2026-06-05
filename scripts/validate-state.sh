#!/usr/bin/env bash
# validate-state.sh — validate a buildpath state file against its JSON schema.
#
# Detects which schema to use by file path:
#   .buildpath/build-path.yaml           -> build-path.schema.json
#   .buildpath/memories/*.md             -> memory.schema.json
#   .buildpath/inbox.md                  -> inbox.schema.json
#   anything else                        -> error, exit 1
#
# Exits 0 on success, 1 on validation error or any other failure.
# Prints only "validate-state: <path> OK" on success; errors to stderr.

set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "validate-state: usage: $0 <file>" >&2
  exit 1
fi

file_path="$1"

if [[ ! -f "$file_path" ]]; then
  echo "validate-state: file does not exist: $file_path" >&2
  exit 1
fi

# Resolve plugin root. Prefer the env var (set when installed), else derive
# from this script's location (for dev / CI).
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"

# Detect which schema to use based on the file path.
file_basename=$(basename "$file_path")
file_dirname=$(basename "$(dirname "$file_path")")
file_grandparent=$(basename "$(dirname "$(dirname "$file_path")")")

schema_name=""
schema_path=""

if [[ "$file_basename" == "build-path.yaml" && "$file_dirname" == ".buildpath" ]]; then
  schema_name="build-path"
  schema_path="$PLUGIN_ROOT/schema/build-path.schema.json"
elif [[ "$file_basename" == "inbox.md" && "$file_dirname" == ".buildpath" ]]; then
  schema_name="inbox"
  schema_path="$PLUGIN_ROOT/schema/inbox.schema.json"
elif [[ "$file_basename" == *.md && "$file_dirname" == "memories" && "$file_grandparent" == ".buildpath" ]]; then
  schema_name="memory"
  schema_path="$PLUGIN_ROOT/schema/memory.schema.json"
else
  echo "validate-state: not a buildpath state file: $file_path" >&2
  exit 1
fi

if [[ ! -f "$schema_path" ]]; then
  echo "validate-state: schema not found: $schema_path" >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "validate-state: python3 not found. Install Python 3 and the required modules: pip install jsonschema pyyaml" >&2
  exit 1
fi

# Run validation. Python reads the file, parses per schema type, validates,
# and prints results. All errors go to stderr; only the OK line goes to stdout.
python3 - "$file_path" "$schema_path" "$schema_name" <<'PYEOF'
import sys
import json
import re


def parse_memory_frontmatter(text, file_path):
    """Extract YAML frontmatter between the first pair of '---' markers."""
    lines = text.split('\n')
    if not lines or lines[0].strip() != '---':
        raise ValueError("missing opening '---' frontmatter delimiter")
    end_idx = None
    for i, line in enumerate(lines[1:], start=1):
        if line.strip() == '---':
            end_idx = i
            break
    if end_idx is None:
        raise ValueError("missing closing '---' frontmatter delimiter")
    fm_text = '\n'.join(lines[1:end_idx])
    data = yaml.safe_load(fm_text)
    if data is None:
        return {}
    if not isinstance(data, dict):
        raise ValueError("frontmatter is not a YAML mapping")
    return data


def _split_with_separators(content, separators):
    """Split content on the first matching separator. Returns (left, right)."""
    for sep in separators:
        if sep in content:
            left, right = content.split(sep, 1)
            return left.strip(), right.strip()
    return content.strip(), ''


def parse_inbox(text, file_path):
    """Parse inbox markdown into the JSON shape expected by inbox.schema.json.

    Heading contract (per spec §4.5):
      H1: file title — one per file
      H2: entry header — '## <timestamp> — <description>'
          optional 'Source checkpoint: <id>' line in body
      H3: proposal header — '### Proposal: <type> — <title>'
          body has '**Source:** ...', '**Suggested details:** ...',
          and one status marker '[pending]' | '[approved]' | '[rejected]' | '[edited]'.
    """
    lines = text.split('\n')

    # Extract H1 title.
    title = None
    for line in lines:
        if line.startswith('# ') and not line.startswith('## '):
            title = line[2:].strip()
            break
    if title is None:
        raise ValueError(
            "missing H1 title (expected '# BuildPath Inbox — <project name>')"
        )

    # State: walk lines building entries and proposals.
    entries = []
    current_entry = None
    current_proposal = None
    current_section = None  # 'source' or 'details' or None within a proposal

    def flush_proposal():
        nonlocal current_proposal, current_section
        if current_proposal is not None and current_entry is not None:
            current_entry['proposals'].append({
                'type': current_proposal['type'],
                'title': current_proposal['title'],
                'source': current_proposal['source'].strip(),
                'suggested_details': current_proposal['suggested_details'].strip(),
                'status': current_proposal['status'],
            })
        current_proposal = None
        current_section = None

    def flush_entry():
        nonlocal current_entry
        if current_entry is not None:
            entries.append(current_entry)
        current_entry = None

    for line in lines:
        # H1 — already captured, skip any further H1 lines.
        if line.startswith('# ') and not line.startswith('## '):
            continue

        # H2 entry header
        if line.startswith('## ') and not line.startswith('### '):
            content = line[3:].strip()
            timestamp, description = _split_with_separators(content, (' \u2014 ', ' -- '))
            flush_proposal()
            flush_entry()
            current_entry = {
                'timestamp': timestamp,
                'source_checkpoint': '',
                '_description': description,
                'proposals': [],
            }
            continue

        # H3 proposal header
        if line.startswith('### ') and not line.startswith('#### '):
            content = line[4:].strip()
            if content.startswith('Proposal:'):
                rest = content[len('Proposal:'):].strip()
            else:
                rest = content
            ptype, ptitle = _split_with_separators(rest, (' \u2014 ', ' -- '))
            flush_proposal()
            current_proposal = {
                'type': ptype,
                'title': ptitle,
                'source': '',
                'suggested_details': '',
                'status': None,
            }
            current_section = None
            continue

        stripped = line.strip()

        # Inside a proposal
        if current_proposal is not None:
            if stripped in ('[pending]', '[approved]', '[rejected]', '[edited]'):
                current_proposal['status'] = stripped[1:-1]
                continue
            if stripped.startswith('**Source:**'):
                current_proposal['source'] = stripped[len('**Source:**'):].strip()
                current_section = 'source'
                continue
            if stripped.startswith('**Suggested details:**'):
                current_proposal['suggested_details'] = stripped[
                    len('**Suggested details:**'):
                ].strip()
                current_section = 'details'
                continue
            if (
                stripped.startswith('**')
                and stripped.endswith('**')
                and len(stripped) > 4
            ):
                # Unknown bold marker — leave the current section.
                current_section = None
                continue
            if current_section == 'source' and stripped:
                current_proposal['source'] += ' ' + stripped
            elif current_section == 'details' and stripped:
                current_proposal['suggested_details'] += ' ' + stripped
            continue

        # Inside an entry, before any proposal
        if current_entry is not None:
            if stripped.startswith('Source checkpoint:'):
                current_entry['source_checkpoint'] = stripped[
                    len('Source checkpoint:')
                ].strip()

    flush_proposal()
    flush_entry()

    # Post-process: if 'Source checkpoint:' was not given, try to extract an
    # id (e.g., '1.1') from the H2 description.
    cp_pattern = re.compile(r'\b(\d+\.\d+)\b')
    for entry in entries:
        desc = entry.pop('_description', '')
        if not entry.get('source_checkpoint'):
            m = cp_pattern.search(desc)
            if m:
                entry['source_checkpoint'] = m.group(1)

    return {'title': title, 'entries': entries}


# ---- main ----

file_path = sys.argv[1]
schema_path = sys.argv[2]
schema_name = sys.argv[3]

# Import required modules — friendly error on missing ones.
try:
    import yaml
except ImportError:
    sys.stderr.write(
        "validate-state: missing python module 'pyyaml'. "
        "Install with: pip install jsonschema pyyaml\n"
    )
    sys.exit(1)
try:
    import jsonschema
    from jsonschema import Draft202012Validator
except ImportError:
    sys.stderr.write(
        "validate-state: missing python module 'jsonschema'. "
        "Install with: pip install jsonschema pyyaml\n"
    )
    sys.exit(1)

# Read the file under validation.
try:
    with open(file_path, 'r', encoding='utf-8') as f:
        raw = f.read()
except OSError as e:
    sys.stderr.write(f"validate-state: cannot read {file_path}: {e}\n")
    sys.exit(1)
except UnicodeDecodeError as e:
    sys.stderr.write(f"validate-state: {file_path} is not valid UTF-8: {e}\n")
    sys.exit(1)

# Read the schema.
try:
    with open(schema_path, 'r', encoding='utf-8') as f:
        schema = json.load(f)
except (OSError, json.JSONDecodeError) as e:
    sys.stderr.write(f"validate-state: cannot read schema {schema_path}: {e}\n")
    sys.exit(1)

# Parse the file content into the shape the schema expects.
try:
    if schema_name == 'build-path':
        data = yaml.safe_load(raw)
        if data is None:
            data = {}
        elif not isinstance(data, dict):
            sys.stderr.write(
                f"validate-state: {file_path}: expected a YAML mapping at top level\n"
            )
            sys.exit(1)
    elif schema_name == 'memory':
        data = parse_memory_frontmatter(raw, file_path)
    elif schema_name == 'inbox':
        data = parse_inbox(raw, file_path)
    else:
        sys.stderr.write(f"validate-state: unknown schema: {schema_name}\n")
        sys.exit(1)
except yaml.YAMLError as e:
    sys.stderr.write(f"validate-state: YAML parse error in {file_path}: {e}\n")
    sys.exit(1)
except ValueError as e:
    sys.stderr.write(f"validate-state: parse error in {file_path}: {e}\n")
    sys.exit(1)

# Validate.
validator = Draft202012Validator(schema)
errors = sorted(
    validator.iter_errors(data), key=lambda e: list(e.absolute_path)
)

if errors:
    for err in errors:
        path = "/".join(str(p) for p in err.absolute_path) or "<root>"
        sys.stderr.write(
            f"validate-state: {file_path}: {path}: {err.message}\n"
        )
        if err.instance is not None:
            try:
                instance_repr = json.dumps(
                    err.instance, ensure_ascii=False, default=str
                )
            except (TypeError, ValueError):
                instance_repr = repr(err.instance)
            if len(instance_repr) > 300:
                instance_repr = instance_repr[:300] + "..."
            sys.stderr.write(f"  value: {instance_repr}\n")
    sys.exit(1)

print(f"validate-state: {file_path} OK")
PYEOF
