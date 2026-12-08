#!/usr/bin/env bash
#
# Skillcraft - Validate skill structures and frontmatter
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SKILLS_DIR="${REPO_ROOT}/skills"

SYSTEM_VALIDATOR="/home/ubuntu/.codex/skills/.system/skill-creator/scripts/quick_validate.py"

echo "=========================================="
echo "Skillcraft Validator"
echo "Scanning: ${SKILLS_DIR}"
echo "=========================================="

FAILED=0
CHECKED=0

for item in "${SKILLS_DIR}"/*; do
  if [[ -d "${item}" ]]; then
    skill_name="$(basename "${item}")"
    CHECKED=$((CHECKED + 1))
    echo -n "Checking skill [${skill_name}]... "

    if ! output="$(python3 - "${item}" 2>&1 <<'PY'
import re
import sys
from pathlib import Path

import yaml

folder = Path(sys.argv[1])
name = folder.name
if not re.fullmatch(r"[a-z][a-z0-9]*", name):
    sys.exit("Skill directory name must be a lowercase English identifier")

for relative in ("SKILL.md", "README.md", "agents/openai.yaml"):
    if not (folder / relative).is_file():
        sys.exit(f"{relative} is missing")
if not (folder / "references").is_dir():
    sys.exit("references/ is missing")

skill = (folder / "SKILL.md").read_text(encoding="utf-8")
frontmatter = re.match(r"^---\n(.*?)\n---[ \t]*(?:\n|$)", skill, re.DOTALL)
if frontmatter is None:
    sys.exit("SKILL.md is missing YAML frontmatter")

try:
    definition = yaml.safe_load(frontmatter[1])
    metadata = yaml.safe_load((folder / "agents/openai.yaml").read_text(encoding="utf-8"))
except yaml.YAMLError as error:
    sys.exit(f"Invalid YAML: {error}")

if not isinstance(definition, dict) or definition.get("name") != name:
    sys.exit(f"SKILL.md name must match the directory name: {name}")
if not isinstance(definition.get("description"), str) or not definition["description"].strip():
    sys.exit("SKILL.md description must be a nonempty string")

interface = metadata.get("interface") if isinstance(metadata, dict) else None
if not isinstance(interface, dict):
    sys.exit("agents/openai.yaml must define an interface mapping")
if interface.get("display_name") != name:
    sys.exit(f"interface.display_name must match the directory name: {name}")
for field in ("short_description", "brand_color", "default_prompt"):
    if not isinstance(interface.get(field), str) or not interface[field].strip():
        sys.exit(f"interface.{field} must be a nonempty string")

policy = metadata.get("policy", {})
if not isinstance(policy, dict) or not isinstance(policy.get("allow_implicit_invocation", True), bool):
    sys.exit("policy.allow_implicit_invocation must be a boolean")
PY
)"; then
      echo "FAIL: ${output}"
      FAILED=$((FAILED + 1))
      continue
    fi

    if [[ -f "${SYSTEM_VALIDATOR}" ]] && ! output="$(python3 "${SYSTEM_VALIDATOR}" "${item}" 2>&1)"; then
      echo "FAIL: ${output}"
      FAILED=$((FAILED + 1))
      continue
    fi

    echo "OK"
  fi
done

echo "=========================================="
echo "Checked ${CHECKED} skills. Failures: ${FAILED}"
if [[ ${FAILED} -ne 0 ]]; then
  exit 1
fi
echo "All skills passed validation!"
