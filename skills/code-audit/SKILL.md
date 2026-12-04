---
name: code-audit
version: "0.5.0"
description: >
  Comprehensive read-only code audit for any repository. Orchestrates SAST tools
  (ruff, bandit, semgrep, radon, eslint, tflint, etc.), skills-hub AI skills
  (cto-review, security-review, tech-debt, code-smell), and custom analysis passes
  (error handling, test gaps, complexity deep dive) to produce a unified audit report.
  Use when: "audit this repo", "code audit", "full repo review", "code review the
  whole repo", "check code quality", or "/code-audit [path]".
---

# Code Audit

Comprehensive read-only audit of any repository. Produces a unified markdown report
covering architecture, security, code quality, error handling, test gaps, complexity,
and technical debt.

## When to Use This Skill

Use this skill when the request involves:
- Auditing an entire repository or major subsystem
- Comprehensive code quality review (not just a PR diff)
- Finding architectural issues, code smells, or spaghetti code
- Identifying test gaps and untested error paths
- Getting an overall health assessment of a codebase
- Any request like "audit this repo", "how healthy is this codebase", "full code review"

Do NOT use for:
- Reviewing a specific PR or diff (use the `review` skill instead)
- Security-only review (use `security-review` directly for faster results)
- Fixing code (this is read-only; it produces a report, not changes)

## Read-Only Contract

This skill never modifies the target repository. Specifically:
- It does NOT modify any source file, config, or git state in the repo
- It writes the report to the session files directory (outside the repo)
- It installs SAST tools into a temporary location (temp venv), not the project
- It may install missing skills-hub skills globally (with user confirmation)

## Host Mechanics

This skill runs in GitHub Copilot CLI and in Claude Code. Where the hosts differ,
the rest of this skill uses these terms:

- **The question tool:** `ask_user` in Copilot, `AskUserQuestion` in Claude Code.
- **The subagent tool:** the `task` tool in Copilot, the `Agent` tool in Claude
  Code. Agent types map as follows: Copilot `agent_type: "general-purpose"` is
  Claude Code `subagent_type: "general-purpose"`, and Copilot
  `agent_type: "explore"` is Claude Code `subagent_type: "Explore"`. Copilot's
  `name` maps to the `Agent` tool's `name`. Claude Code subagents run in the
  background and report back with a completion notification, so there is no
  `read_agent` step: issue every `Agent` call for a phase in a single message so
  they run concurrently, and collect each result as its notification arrives.
- **Model tiers:** the rigor ladder's fast, mid, and frontier weights are
  `model: "haiku"`, `"sonnet"`, and `"opus"` on the Claude Code `Agent` tool.
  Those are all Anthropic models: Claude Code's `Agent` tool cannot place a pass
  in another ecosystem. When an ecosystem assignment below cannot be honored,
  record the ecosystem that actually ran on every finding and state the reduced
  spread in the report's methodology section.
- **File tools:** `view`, `glob`, and `grep` in Copilot; `Read` (with `offset`
  and `limit` for line ranges), `Glob`, and `Grep` in Claude Code.
- **The session files directory:** in Copilot, `<session-folder>/files/`, where
  `<session-folder>` is the path given in the `<session_context>` system block at
  the start of the conversation. Claude Code has no built-in equivalent, so use
  `~/.claude/session-files/$CLAUDE_CODE_SESSION_ID/` (Claude Code sets
  `CLAUDE_CODE_SESSION_ID` in every Bash command) and create it with `mkdir -p`
  before the first write. "Session files" below always means this directory.

## Seats and Proportional Rigor

Canonical policy lives in `skill-conductor` ("Multi-Model Review"). The operational
ladder is restated here so this skill behaves correctly when invoked standalone.

Every AI pass in this audit occupies one of three seats:

- **Reporter.** Any model, any cost, any ecosystem. Read-only. Proposes findings
  and a `proposed_severity`. Never final, never blocking. A cheap model reading
  security code and saying "this looks wrong" is useful; it simply does not rule.
- **Adjudicator.** Frontier models only. Decides which findings are real and sets
  `final_severity`. **Must open the cited file and line rather than trusting the
  reporter's description.** A reporter claiming "hardcoded credential at
  auth.py:42" is a lead, not a fact.
- **Deterministic.** Tool scans, criticality classification, merge arithmetic, and
  scoring. No model involved.

No step in this audit is performed by a single model except at the `routine` rung,
where findings are explicitly labeled unadjudicated.

### Criticality classification (deterministic)

Computed per finding as the **maximum** of three independent signals. Any signal
escalates; none de-escalates below the others. This must never be delegated to a
model: whatever decides how hard to look is making the most consequential judgment
in the pipeline.

1. `proposed_severity` from any reporter
2. Sensitivity: the file matches a sensitive path pattern, or contains a
   sensitive content pattern
3. Tool corroboration: a SAST hit (bandit, semgrep, detect-secrets) on the same
   file, within 10 lines

**Sensitive path patterns** (matched case-insensitively against the relative
path):
```
auth, login, logout, session, token, jwt, oauth, saml, sso, credential, secret,
password, passwd, key, keystore, crypto, cipher, encrypt, decrypt, sign, verify,
hash, hmac, iam, policy, permission, role, acl, rbac, sudo, privilege,
migration, schema_change, seed,
upload, download, import, export, deserial, unmarshal, parse,
webhook, callback, proxy, redirect, cors, csrf,
.github/workflows, .gitlab-ci, Jenkinsfile, Dockerfile, docker-compose,
terraform, ansible/vault, k8s, helm, kustomize, .env
```

**Sensitive content patterns.** Path names are a weak signal on their own: the
most dangerous code is frequently in a file named nothing in particular, and a
file named `auth_test_fixtures.py` is not automatically risky. Also escalate any
file containing these, regardless of its name. This is a `grep`, not a judgment,
so it stays deterministic:
```
eval(, exec(, pickle.load, yaml.load(, shell=True, os.system, subprocess.
innerHTML, dangerouslySetInnerHTML, document.write
SELECT .* +, execute(f", execute(" .* %, query(` .* ${
md5, sha1, random.random, Math.random
verify=False, InsecureRequestWarning, NODE_TLS_REJECT_UNAUTHORIZED
AWS_SECRET, PRIVATE KEY, BEGIN RSA
```

**Match these patterns across line breaks, not per line.** A naive line-oriented
`grep` for `execute(f"` misses the extremely common case where the call is split
because a formatter wrapped it:

```python
self.conn.execute(
    f"UPDATE {table} SET {assignments} WHERE id = ?",
    values,
)
```

This is not an edge case; it is the dominant style in any repo with a line-length
limit, because the limit is what forces the break. A real audit found 21 such
sites in a single package while the per-line pattern matched zero of them, which
silently classified every one of them as routine. Use multiline matching:

```bash
# ripgrep: -U enables multiline, (?s) lets . cross newlines
rg -U --pcre2 'execute\(\s*(?s).{0,80}?f"' --glob '!**/tests/**' .
rg -U --pcre2 'execute\(\s*(?s).{0,200}?%\s' .
```

The same applies to `query(`, `raw(`, and any other sink in the list. When a
pattern's whole purpose is to escalate rigor, a false negative in the pattern
silently downgrades the finding it should have caught, and nothing in the report
records that it happened.

**Per-repo overrides.** These defaults suit a general repository. A repo may
narrow or widen them via `.code-audit.yml` at its root:
```yaml
sensitive_paths:
  add: ["billing/", "src/ingest/"]
  remove: ["migration"]     # this repo's migrations are generated and reviewed upstream
critical_repo: true          # applies the run-level multiplier unconditionally
```
Removals must be justified in a comment. Narrowing the list is the cheapest way
to make an audit look clean, so make the choice visible rather than silent.

**Tuning.** This list is the main lever on audit cost, because it decides how
much of the repo earns frontier attention. Both failure directions are real: too
narrow and genuinely risky code gets adjudicated at the routine rung, too broad
and every run pays frontier prices for boilerplate. If the run-level multiplier
is already active for the repo, prefer the narrower list, since everything is
escalating a rung regardless.

### Rigor ladder

| Criticality | Reporters | Adjudicators | Weight | Disputes |
|-------------|-----------|--------------|--------|----------|
| routine (LOW/INFO, insensitive path) | 1 pass | none; labeled unadjudicated | fast | annotate inline |
| standard (MEDIUM, insensitive path) | spread across ecosystems | 2, different ecosystems | mid or better | annotate |
| elevated (HIGH, or MEDIUM in sensitive path) | spread, security passes doubled | 2, different ecosystems | frontier | prominent disputed section |
| critical (CRITICAL, any sensitive path, or SAST-corroborated security) | doubled across ecosystems | 3, three ecosystems | frontier, high effort | block and escalate to the user |

**Run-level multiplier:** if the target repo contains production infrastructure or
handles sensitive data, bump every finding up one rung. Detect via sensitive path
density, a `critical_repo: true` override in `.code-audit.yml`, or an explicit
`--critical` flag from the user. A personal project does not get the bump.

### Ecosystems

Anthropic, OpenAI, Google, and Microsoft (MAI). Sibling models within one ecosystem
do not count as separate coverage; they share training lineage and therefore blind
spots. Refer to model families, never version numbers.

**Spread** is the default: distribute reporter passes across ecosystems round-robin.
Same pass count, same cost, multiple lineages. **Doubling** (the same pass in two
ecosystems) is reserved for security-critical passes and for critical findings.

## Invocation

**Input:** Optional `target_path` (defaults to repo root). Everything else is
auto-detected.

**Output:** Written to session files: `<session-files>/audit-report-<repo>-<branch-slug>-<date>.md`

The filename includes:
- `<repo>`: repository name (e.g., `tachikoma`)
- `<branch-slug>`: first 2-3 words of branch name after prefix (e.g., `credential-backend` from `feature/credential-backend-abstraction`)
- `<date>`: YYYY-MM-DD

This ensures multiple audits in the same session (or across sessions) never overwrite each other.

`<session-files>` is the session files directory defined in "Host Mechanics"
above. In Copilot, the session folder path is provided in the `<session_context>`
system block at the start of the conversation; use that path, whose `files/`
subdirectory is the standard location for persistent session artifacts. In
Claude Code, use `~/.claude/session-files/$CLAUDE_CODE_SESSION_ID/`.

If the user specifies a custom output path (e.g., `--output ~/reports/audit.md`),
use that instead of the session default.

When invoked, proceed to Phase 1.

## Exclusion Rules (canonical list)

All phases reference this single list. Tool-specific syntax varies but the
semantics are the same: never scan these directories or file patterns.

**Excluded directories:**
`node_modules/`, `.venv/`, `venv/`, `env/`, `.env/`, `dist/`, `build/`, `out/`,
`target/`, `.terraform/`, `.terragrunt-cache/`, `vendor/`, `third_party/`,
`__pycache__/`, `.mypy_cache/`, `.ruff_cache/`, `.pytest_cache/`, `.git/`,
`generated/`, `gen/`, `auto_generated/`, `codegen/`

**Excluded file patterns:**
`*_pb2.py`, `*_pb2_grpc.py`, `*.pb.go`, `*.min.js`, `*.min.css`

**Additional rules:**
- Respect `.gitignore` patterns where tools support it
- Do not scan lock files (`package-lock.json`, `poetry.lock`, `Cargo.lock`)
  for code quality; they may be scanned for secrets only

When a tool requires its own exclusion syntax, translate from this canonical
list. Do not invent additional exclusions without noting them in the methodology.

## Token Budget and Context Management

For repos exceeding ~50K LOC, context pressure becomes the primary execution risk.
Follow these rules to prevent context exhaustion:

1. **Summarize tool outputs immediately.** After each tool runs, extract only:
   finding count, severity distribution, and top 10 findings by severity. Do not
   carry raw JSON forward into later phases.

2. **Use sub-agents for Phase 4 passes** so each custom pass gets a fresh context
   window. Pass only the relevant tool summaries as input, not full raw output.

3. **Write intermediate findings between phases.** After Phase 2 completes, write
   a `tool-scan-summary.md` to session files. After Phase 3, write
   `ai-agent-summary.md`. Phase 5 reads these files rather than relying on
   conversation memory.

4. **Progressive disclosure in the report.** List all CRITICAL and HIGH findings
   individually. For MEDIUM: list top 10, then "and N more in category X." For
   LOW: summarize as a count table by category. For INFO: one-line summary only.

5. **Size gate adjustment.** If the repo exceeds 100K LOC, the size gate (Step 1.4)
   offers scoping. Between 50K-100K LOC, note: "Large repo; applying context
   management." No user prompt needed.

## Phase 1: Reconnaissance and Tool Setup

Run these steps sequentially at the start of every audit.

### Step 1.1: Detect repository stack

Scan the repo root for manifest and config files to determine which languages,
frameworks, and tools are in use:

| Manifest file | Indicates |
|--------------|-----------|
| `pyproject.toml`, `setup.py`, `setup.cfg`, `requirements.txt`, `Pipfile` | Python |
| `package.json` | JavaScript / TypeScript |
| `tsconfig.json` | TypeScript (confirms JS detection) |
| `go.mod` | Go |
| `Cargo.toml` | Rust |
| `*.tf` | Terraform |
| `ansible.cfg`, `playbooks/`, `roles/` | Ansible |
| `Gemfile` | Ruby |
| `pom.xml`, `build.gradle` | Java |
| `composer.json` | PHP |
| `.gitlab-ci.yml` | GitLab CI |
| `.github/workflows/*.yml` | GitHub Actions CI |
| `Dockerfile`, `docker-compose.yml` | Docker |

Use the file tools (`glob` and `view` in Copilot, `Glob` and `Read` in Claude
Code) to check for these files. Record all detected stacks.

**Coverage check (deterministic, required).** Manifest detection fails silently:
a stack with no matching manifest in the table is simply never audited, and the
report gives no sign that anything was skipped. Verify detection against the
actual file census rather than trusting it.

```bash
# Census of source file extensions, largest first
git -C "$TARGET_PATH" ls-files \
  | sed -n 's/.*\.\([a-zA-Z0-9]*\)$/\1/p' \
  | sort | uniq -c | sort -rn | head -25
```

Compare the census against the detected stacks. If any extension accounting for
more than 5% of tracked files maps to no detected stack, the detection is
incomplete. Do not proceed silently:

1. Add the stack if it is recognizable (the table is not exhaustive).
2. If no tooling exists for it, record it in the RepoProfile as an
   **uncovered stack** and surface it in the report's Coverage section.

An audit that quietly skips 30% of a repo is worse than no audit, because it
reports a clean bill of health for code nobody examined.

### Step 1.2: Collect repo metrics

Run these commands to gather baseline metrics. Apply the canonical exclusion
rules from the "Exclusion Rules" section above. The helper variable below
encodes them for `find`:

```bash
# Build exclusion args from canonical list (define once, reuse below)
EXCL="-not -path './.git/*' -not -path './node_modules/*' -not -path './.venv/*' \
  -not -path './venv/*' -not -path './env/*' -not -path './.env/*' \
  -not -path './__pycache__/*' -not -path './dist/*' -not -path './build/*' \
  -not -path './out/*' -not -path './.terraform/*' -not -path './.terragrunt-cache/*' \
  -not -path './vendor/*' -not -path './third_party/*' -not -path './target/*' \
  -not -path './generated/*' -not -path './gen/*' -not -path './auto_generated/*' \
  -not -path './codegen/*' -not -path './.mypy_cache/*' -not -path './.ruff_cache/*' \
  -not -path './.pytest_cache/*' -not -name '*_pb2.py' -not -name '*_pb2_grpc.py' \
  -not -name '*.pb.go' -not -name '*.min.js' -not -name '*.min.css'"

# Total files
eval "find . -type f $EXCL" | wc -l

# LOC estimate (source code only - excludes config/data)
eval "find . -type f \( -name '*.py' -o -name '*.js' -o -name '*.ts' -o -name '*.tsx' \
  -o -name '*.go' -o -name '*.rs' -o -name '*.rb' -o -name '*.java' \) $EXCL" \
  | xargs wc -l 2>/dev/null | tail -1

# Config/IaC LOC (separate count - do not add to source LOC)
eval "find . -type f \( -name '*.tf' -o -name '*.yml' -o -name '*.yaml' \
  -o -name '*.toml' -o -name '*.json' \) $EXCL" \
  | xargs wc -l 2>/dev/null | tail -1

# Largest source files (top 20)
eval "find . -type f \( -name '*.py' -o -name '*.js' -o -name '*.ts' -o -name '*.go' \) $EXCL" \
  | xargs wc -l 2>/dev/null | sort -rn | head -20

# Max directory depth
eval "find . -type d $EXCL" | awk -F/ '{print NF-1}' | sort -rn | head -1
```

### Step 1.3: Read existing CI configuration

If `.gitlab-ci.yml` or `.github/workflows/` exists, read the CI config to understand
which checks already run. Note:
- Which linters are configured (ruff, eslint, pylint, etc.)
- Which security scanners run (bandit, semgrep, snyk, etc.)
- Whether tests run and with what coverage tool
- Whether type checking is configured (mypy, tsc, etc.)

This informs the report: "Your CI already checks X, Y, Z."

### Step 1.4: Size gate

If LOC exceeds 100,000:

> "This is a large repository (~N LOC). A full audit will be token-intensive and
> may take a while. Would you like to scope the audit to a specific directory, or
> proceed with the full repo?"

Ask with the question tool (`ask_user` in Copilot, `AskUserQuestion` in Claude
Code) with choices: `["Proceed with full repo", "Scope to a subdirectory"]`

If the user chooses to scope, ask for the target path.

### Step 1.5: Install SAST tools

Based on detected stacks, install missing SAST tools into a temporary venv:

```bash
# Create temp venv for audit tools
AUDIT_VENV=$(mktemp -d)/audit-venv
python3 -m venv "$AUDIT_VENV"
AUDIT_PIP="$AUDIT_VENV/bin/pip"
AUDIT_BIN="$AUDIT_VENV/bin"
```

Install tools per detected stack:

| Stack | Install command |
|-------|----------------|
| Python | `$AUDIT_PIP install -q ruff bandit radon vulture` |
| JS/TS | Check if eslint is already in node_modules; do not npm install into the project. |
| Terraform | Check if `tflint` and `checkov` are on PATH. If not, `$AUDIT_PIP install -q checkov` (tflint requires binary install, skip if not available). |
| Ansible | `$AUDIT_PIP install -q ansible-lint` |
| Go | Check if `staticcheck` and `gosec` are on PATH. Skip if not (Go tools require go install). |
| General | `$AUDIT_PIP install -q detect-secrets` |

**Semgrep:** Do NOT install semgrep for the audit (200MB+ package, slow install).
If `semgrep` is already available on the system PATH, use it opportunistically.
Otherwise, rely on Bandit (Python security) and the security-review AI skill
(cross-language pattern detection).

For each tool, log success or failure. Never abort on a tool install failure.

After installing, verify tools are callable:

```bash
$AUDIT_BIN/ruff --version 2>/dev/null && echo "ruff: OK" || echo "ruff: FAILED"
$AUDIT_BIN/bandit --version 2>/dev/null && echo "bandit: OK" || echo "bandit: FAILED"
$AUDIT_BIN/radon --version 2>/dev/null && echo "radon: OK" || echo "radon: FAILED"
$AUDIT_BIN/vulture --version 2>/dev/null && echo "vulture: OK" || echo "vulture: FAILED"
$AUDIT_BIN/detect-secrets --version 2>/dev/null && echo "detect-secrets: OK" || echo "detect-secrets: FAILED"
$AUDIT_BIN/ansible-lint --version 2>/dev/null && echo "ansible-lint: OK" || echo "ansible-lint: FAILED"
$AUDIT_BIN/checkov --version 2>/dev/null && echo "checkov: OK" || echo "checkov: FAILED"
command -v semgrep &>/dev/null && echo "semgrep: OK (pre-installed)" || echo "semgrep: NOT FOUND (skip)"
command -v tflint &>/dev/null && echo "tflint: OK" || echo "tflint: NOT FOUND (skip)"
command -v staticcheck &>/dev/null && echo "staticcheck: OK" || echo "staticcheck: NOT FOUND (skip)"
command -v gosec &>/dev/null && echo "gosec: OK" || echo "gosec: NOT FOUND (skip)"
```

### Step 1.6: Check skills-hub dependencies

Check if the required skills-hub skills are installed:

```bash
for skill in cto-review security-review tech-debt code-smell; do
  if [ -d "$HOME/.copilot/skills/$skill" ] || \
     [ -d "$HOME/.copilot/skills/gstack-$skill" ] || \
     [ -d "$HOME/.claude/skills/$skill" ] || \
     [ -d "$HOME/.claude/skills/gstack-$skill" ]; then
    echo "$skill: installed"
  else
    echo "$skill: MISSING"
  fi
done
```

If any are missing, collect the missing skill names and inform the user:

> "The following skills-hub skills are not installed and will be needed for AI
> reasoning passes: [comma-separated list]. Install them now with
> `npx @skills-hub-ai/cli install [skill]`?"

Ask with the question tool (`ask_user` in Copilot, `AskUserQuestion` in Claude
Code) with choices: `["Yes, install them", "Skip AI reasoning passes"]`

If installing, run the install commands. If skipped, note in the report methodology
that those passes were unavailable.

After Phase 1 completes, you have a `RepoProfile` (mental model, not a data
structure): detected stacks, file counts, LOC, CI config summary, available tools,
available skills.

**Critical execution note:** Launch Phase 3 AI agents IMMEDIATELY after Phase 1,
before waiting for Phase 2 tool scans to complete. Phase 3 agents do not depend
on Phase 2 output; they read source code directly. Running Phases 2 and 3 in
parallel saves 10-15 minutes on a typical audit. The orchestrator (you) should:

1. Start all Phase 2 tool commands (bash, background)
2. Immediately launch all Phase 3 sub-agents (the subagent tool, background in
   Copilot, one concurrent batch in Claude Code)
3. Collect results from both as they complete
4. Write intermediate summaries after both finish

## Phase 2: Automated Tool Scans (parallel)

Run all available SAST tools in parallel using background bash commands or sub-agents.
Each tool produces raw output that will be normalized later.

**Exclusion rules:** Apply the canonical exclusion list from the "Exclusion Rules"
section above. Translate to each tool's syntax as needed.

### Tool Output Handling

For every tool execution:
1. Separate stdout from stderr: `tool args >tool-stdout.txt 2>tool-stderr.txt`
2. If JSON output is requested and the result is malformed or unparseable,
   re-run the tool with text output format and parse manually.
3. If text output is also unusable, record as `TOOL_ERROR` with the first
   20 lines of stderr. **Never treat a tool error as "no findings."**
4. After each tool completes, immediately extract a summary: finding count,
   severity distribution, and top 10 findings by severity. Discard raw output
   from context (write to session files if needed for the report appendix).

### Tool commands

Run each applicable tool. Use `--format json` or equivalent where available.
Fall back to text format if JSON parsing fails.

**Python tools** (if Python detected):

```bash
# Ruff: lint violations
$AUDIT_BIN/ruff check . --output-format json --exclude node_modules,.venv,venv,dist,build,__pycache__,.git 2>ruff-stderr.txt

# Bandit: security findings (text format is more reliable than JSON at project root)
$AUDIT_BIN/bandit -r . -f txt --exclude .venv,venv,node_modules,dist,build,.git -ll 2>bandit-stderr.txt

# Semgrep (only if pre-installed on system PATH)
if command -v semgrep &>/dev/null; then
  semgrep scan --config auto --json \
    --exclude node_modules --exclude .venv --exclude venv --exclude vendor \
    --exclude dist --exclude build --exclude out --exclude target \
    --exclude .terraform --exclude generated --exclude __pycache__ \
    --exclude .git \
    . 2>semgrep-stderr.txt
fi

# Radon: cyclomatic complexity
$AUDIT_BIN/radon cc . -s -j --exclude "node_modules,venv,.venv,dist,build" 2>radon-cc-stderr.txt

# Radon: maintainability index
$AUDIT_BIN/radon mi . -s -j --exclude "node_modules,venv,.venv,dist,build" 2>radon-mi-stderr.txt

# Vulture: dead code
$AUDIT_BIN/vulture . --exclude "node_modules,venv,.venv,dist,build,.git" 2>vulture-stderr.txt

# Mypy: type errors (only if mypy config exists AND mypy is installed)
if [ -f "mypy.ini" ] || [ -f "setup.cfg" ] || grep -q '\[tool.mypy\]' pyproject.toml 2>/dev/null; then
  if $AUDIT_BIN/mypy --version &>/dev/null; then
    $AUDIT_BIN/mypy . --no-error-summary 2>mypy-stderr.txt
  fi
fi

# detect-secrets: hardcoded secrets
$AUDIT_BIN/detect-secrets scan \
  --exclude-files 'node_modules/|\.venv/|venv/|vendor/|dist/|build/|\.git/|generated/|__pycache__/|\.terraform/' \
  . 2>detect-secrets-stderr.txt
```

**detect-secrets post-scan filtering:**

`detect-secrets` produces high false-positive rates on data files, test fixtures,
and hex/base64 content. After scanning, filter results before counting findings:

1. **Exclude data-heavy files:** Files with >50 findings are almost certainly data
   files (e.g., quote databases, test fixtures, seed data). Remove them from the
   finding count and note: "Excluded N files with >50 detections each (likely data)."
2. **Filter by secret type:** `Hex High Entropy String` findings in `.py` data files,
   `.json` fixtures, and `.yaml` seed files are nearly always false positives.
   Downgrade these to INFO unless they appear in config files, env files, or code
   that handles credentials.
3. **Cross-reference with .gitignore:** Findings in gitignored files are lower risk
   (they won't be committed). Note but do not count them toward the finding total.
4. **Confidence threshold:** Only count findings with confidence > 3 (on detect-secrets'
   internal scale) as actionable. Lower-confidence findings go in the appendix.

**JS/TS tools** (if JS/TS detected):

```bash
# ESLint (only if config exists in the project)
if [ -f ".eslintrc.js" ] || [ -f ".eslintrc.json" ] || [ -f ".eslintrc.yml" ] || [ -f "eslint.config.js" ] || [ -f "eslint.config.mjs" ]; then
  npx eslint . --format json 2>eslint-stderr.txt
fi

# Semgrep (only if pre-installed and not already run in Python section)
if command -v semgrep &>/dev/null && [ ! -f "semgrep-stderr.txt" ]; then
  semgrep scan --config auto --json \
    --exclude node_modules --exclude .venv --exclude venv --exclude vendor \
    --exclude dist --exclude build --exclude out --exclude target \
    --exclude .terraform --exclude generated --exclude __pycache__ \
    --exclude .git \
    . 2>semgrep-stderr.txt
fi
```

**Terraform tools** (if Terraform detected):

```bash
# tflint (if available)
if command -v tflint &>/dev/null; then
  tflint --format json 2>&1
fi

# checkov
$AUDIT_BIN/checkov -d . --output json --quiet 2>&1
```

**Ansible tools** (if Ansible detected):

```bash
# ansible-lint (only if config exists or playbooks directory found)
$AUDIT_BIN/ansible-lint -f json 2>&1
```

**Go tools** (if Go detected):

```bash
# staticcheck (if available)
if command -v staticcheck &>/dev/null; then
  staticcheck -f json ./... 2>&1
fi

# gosec (if available)
if command -v gosec &>/dev/null; then
  gosec -fmt json ./... 2>&1
fi
```

### Tool execution contract

For each tool, record the outcome:

- **Success with findings**: tool ran and produced output. Save the output.
- **Success with no findings**: tool ran and produced empty/clean output. Note in methodology.
- **Tool failure**: tool could not run. Record the error message. Do NOT treat as
  "no findings." Note prominently in the report methodology section.

Tools that require project-specific config (mypy without type stubs, eslint without
config, terraform validate without init) are skipped with a note:
"Skipped [tool]: no project configuration found."

### Coverage data

**Coverage collection is intentionally omitted.** Running tests may have side
effects (DB writes, file creation, API calls) that violate the read-only contract.
Test gap analysis in Phase 4b uses structural heuristics instead:
- File naming conventions (test_*.py, *.test.ts, *_test.go)
- Radon complexity scores cross-referenced with test file existence
- Public API surface analysis

If the user explicitly requests coverage data and confirms they accept potential
side effects, you may offer to run it as a separate step outside the audit flow.

After all tools complete, collect their outputs and proceed to Phase 4.

## Phase 3: AI Reasoning Passes (parallel with Phase 2)

Dispatch skills-hub skills as sub-agents in parallel. Each skill runs autonomously
against the repo. Use the subagent tool (`task` in Copilot, `Agent` in Claude
Code) to launch each as a background agent:

### Dispatch all four skills simultaneously

Launch all four skills as background agents using the subagent tool. Replace
`<REPO_PATH>` below with the actual absolute path to the repository root (from
`git rev-parse --show-toplevel` or `pwd`).

All four occupy the **reporter** seat: read-only, proposing findings that Phase 5
adjudicates. Any model may fill a reporter seat.

**Ecosystem assignment.** Spread the four passes round-robin across ecosystems
(Anthropic, OpenAI, Google, MAI) using the `model` parameter on the subagent
tool. In Claude Code that parameter selects only Anthropic tiers; see "Host
Mechanics" for how to record the shortfall.
Four passes across four lineages costs the same as four passes on one and covers
markedly more ground, because models within an ecosystem share blind spots.

**Double the security pass.** Security review runs twice, in two different
ecosystems, because a missed vulnerability is the most expensive class of miss in
this audit. Both results feed adjudication as independent reporters; agreement
across lineages is corroborating evidence, and disagreement surfaces as a dispute
rather than being averaged away.

Record the assigned ecosystem on every finding a pass emits.

Each agent is launched with `agent_type="general-purpose"` and `mode="background"`.
Use `read_agent` to collect results after all agents complete. In Claude Code,
launch them as four `Agent` calls in one message, with the `subagent_type`,
`description`, and `prompt` given below (Copilot `agent_type` maps to
`subagent_type` as listed in "Host Mechanics"); the results return to you
directly, so there is no `read_agent` step.

**Agent 1: CTO Review**

Use the subagent tool (Copilot parameters; see "Host Mechanics" for Claude Code):
- `agent_type`: `"general-purpose"`
- `mode`: `"background"`
- `name`: `"cto-review-pass"`
- `description`: `"CTO architecture review"`
- `prompt`: `"You are running a CTO-level architecture review of this repository. Follow the /cto-review skill instructions. Evaluate: architecture decisions, scaling readiness, engineering velocity, technical debt ratio, security posture, team scalability, and cost efficiency. Produce a complete report. Repository root: <REPO_PATH>"`

**Agent 2: Security Review**

Use the subagent tool (Copilot parameters; see "Host Mechanics" for Claude Code):
- `agent_type`: `"general-purpose"`
- `mode`: `"background"`
- `name`: `"security-review-pass"`
- `description`: `"Security audit"`
- `prompt`: `"You are running a comprehensive security review of this repository. Follow the /security-review skill instructions. Cover OWASP Top 10, auth audit, injection analysis, data flow tracing, secrets management, and session/transport security. Produce a complete report with file:line citations. Repository root: <REPO_PATH>"`

**Agent 3: Tech Debt**

Use the subagent tool (Copilot parameters; see "Host Mechanics" for Claude Code):
- `agent_type`: `"general-purpose"`
- `mode`: `"background"`
- `name`: `"tech-debt-pass"`
- `description`: `"Technical debt inventory"`
- `prompt`: `"You are running a technical debt inventory of this repository. Follow the /tech-debt skill instructions. Scan for TODO/FIXME/HACK markers, high-churn files, cyclomatic complexity hotspots, duplicated code, god objects (500+ lines), circular dependencies, and architectural inconsistencies. Produce a scored priority backlog with a debt score. Repository root: <REPO_PATH>"`

**Agent 4: Code Smell**

Use the subagent tool (Copilot parameters; see "Host Mechanics" for Claude Code):
- `agent_type`: `"explore"`
- `mode`: `"background"`
- `name`: `"code-smell-pass"`
- `description`: `"Code smell detection"`
- `prompt`: (see structured prompt below)

The code-smell agent uses `explore` type (not `general-purpose`) because it needs
fast grep/glob scanning across many files rather than deep reasoning on few files.
Use this structured prompt to prevent the agent from stalling on full-file reads:

```
You are scanning a repository for Martin Fowler code smells. Work efficiently:
use grep and glob to find patterns, then read only the specific functions that
match. Do NOT read entire large files.

Repository root: <REPO_PATH>

Scan for these smells in order. For each, use the grep pattern provided, then
read only the matching locations (line-range reads: view in Copilot, Read with
offset and limit in Claude Code), not full files:

1. GOD CLASSES: find files >500 lines:
   find <REPO_PATH> -name '*.py' -o -name '*.ts' -o -name '*.js' | xargs wc -l | sort -rn | head -20
   For each >500 lines, check if it has >10 methods and >5 responsibilities.

2. LONG METHODS: find functions >50 lines. Use grep to find def/function lines,
   then check spacing to the next def.

3. FEATURE ENVY: grep for methods that reference another class/module more than
   their own (look for repeated `other_module.` or `self.other.` patterns).

4. DATA CLUMPS: grep for functions with >4 parameters that share 3+ param names
   with other functions.

5. PRIMITIVE OBSESSION: grep for functions with >3 string parameters or repeated
   isinstance checks.

6. SHOTGUN SURGERY: use grep to find a concept (class name, function name) that
   appears in >5 different files.

7. MESSAGE CHAINS: grep for lines with 3+ chained dots (e.g., a.b.c.d).

Produce a prioritized list of findings with: smell type, file:line, severity
(CRITICAL/HIGH/MEDIUM/LOW), and a one-line refactoring recommendation.
Skip directories: node_modules, .venv, venv, __pycache__, dist, build, .git
```

### Collecting results

Wait for all four agents to complete, with **tiered timeouts:**

| Agent | Timeout | Rationale |
|-------|---------|-----------|
| security-review | 15 min | Deep analysis with verification; most valuable agent |
| cto-review | 12 min | Broad architecture scan across many files |
| tech-debt | 10 min | Focused pattern search with scoring |
| code-smell | 8 min | Grep-heavy explore agent; should finish fast |

**Timeout handling:**
- At the timeout, check agent status with `read_agent`. Claude Code has no
  status check: treat an agent whose result has not returned as still running.
- If an agent is still running, give it 2 more minutes. If still running after
  timeout + 2 minutes, proceed without that agent's results.
- Note timed-out agents in the methodology section: "Agent X timed out after N
  minutes; results unavailable for this run."

**Quality gate on agent output:**
- If an agent's output is less than 100 words, discard it and note as FAILED
  (likely hit an error early and produced no useful analysis).
- If an agent's output contains no file references or severity assessments,
  treat it as low-quality and note in methodology. Still include if it has
  useful narrative content.
- If an agent produces an error message instead of a report, record the error
  and proceed without that agent.

**Graceful degradation:** The audit can produce a useful report with as few as
zero AI agents completing (tool scans + custom passes still provide value).
The report quality improves with each agent that completes successfully.

### Normalizing skill output

Skills produce markdown reports. Extract structured findings on a best-effort basis:

1. Parse severity headings (CRITICAL, HIGH, MEDIUM, LOW, INFO)
2. Extract file paths and line numbers from code blocks and inline references
3. Map to canonical finding schema:
   - `source`: skill name (e.g., "cto-review")
   - `category`: map to `architecture | security | quality | debt | complexity`
   - `severity`: from heading context -> write to `proposed_severity`
   - `ecosystem`: which ecosystem produced this pass
   - `confidence`: default to MEDIUM for AI-reasoning findings
   - `file`, `line`: extracted from references, null if not found
   - `title`, `description`, `risk`, `recommendation`: from finding text
   - leave `criticality`, `final_severity`, `adjudication`, `rationale` unset;
     Phase 5 writes those

4. Findings that cannot be cleanly extracted remain as raw markdown. They are
   included verbatim in the relevant report section and still counted for scoring.

### Write intermediate summary

After all Phase 3 agents complete (or time out), write an `ai-agent-summary.md`
to session files. This file captures the normalized findings from each agent and
is read by Phase 4 and Phase 5 instead of relying on conversation memory.

Include for each agent that completed:
- Agent name and completion status (completed / timed out / failed)
- Number of findings by severity
- Top 5 findings (title, file, severity, one-line description)
- Key themes or patterns identified

For agents that timed out or failed, note: "Agent X: [status]. No findings available."

This file is mandatory for repos over 50K LOC and recommended for all repos.

## Phase 4: Custom Gap Passes (parallel via sub-agents)

These passes run AFTER Phases 2 and 3 complete. They use tool scan results and
skill outputs as context to perform deeper analysis that no existing tool or skill
covers adequately.

**Sub-agent dispatch:** Launch each Phase 4 pass as a separate sub-agent to get
fresh context windows. This prevents context exhaustion from accumulated Phase 2/3
data. Pass only the relevant summaries from `tool-scan-summary.md` and
`ai-agent-summary.md` (written at the end of Phases 2 and 3 respectively), not
raw tool output. Also pass the `AUDIT_VENV` path (`$AUDIT_BIN`) in case a
sub-agent needs to re-run radon or bandit on specific files for verification.

Agent type selection (Copilot `agent_type`; in Claude Code use the matching
`subagent_type` from "Host Mechanics"):
- **4a (Error Handling):** `agent_type="general-purpose"` (needs to read and reason
  about error paths in context).
- **4b (Test Gaps):** `agent_type="explore"` (grep-heavy import scanning across many
  test files; does not need deep reasoning per file).
- **4c (Complexity Deep Dive):** `agent_type="general-purpose"` (needs to read
  functions and reason about structure).

**Ecosystem assignment.** These are reporter seats, so any model qualifies. Assign
4a, 4b, and 4c to three different ecosystems, and to ecosystems different from the
ones handling the equivalent Phase 3 concern where possible. Gap passes exist to
find what earlier passes missed; running them on the same lineage that already
looked defeats the purpose.

Record the assigned ecosystem on every finding.

Launch all three passes in parallel:
- **4a (Error Handling):** Pass the repo path and the list of files with broad
  exception catches from the tool scan summary.
- **4b (Test Gaps):** Pass the repo path, the test file inventory from Phase 1
  metrics, and the radon CC hotspots from the tool scan summary.
- **4c (Complexity Deep Dive):** Pass the repo path, the radon CC top-20
  functions, and any coupling data from the CTO review summary.

Collect results with `read_agent` (in Claude Code, launch the three `Agent`
calls in one message and collect each result as it returns). Timeouts scale
with repo LOC:

| LOC range | Error Handling | Test Gaps | Complexity |
|-----------|---------------|-----------|------------|
| < 50K | 8 min | 5 min | 8 min |
| 50K-100K | 12 min | 8 min | 12 min |
| > 100K | 15 min | 10 min | 18 min |

**Exclusion rules apply to all custom passes.** Use the canonical exclusion list
from the "Exclusion Rules" section. Do not analyze files in excluded directories
or generated files.

**Read-only contract:** This audit is strictly read-only. Sub-agents must NOT
create files in the target repository (some gstack skills create `.gstack/`
directories by default). If a sub-agent prompt template references file creation,
override it: instruct the agent to return findings as text output only, not as
files. The only files this audit creates are in the session workspace
(`tool-scan-summary.md`, `ai-agent-summary.md`, and the final `audit-report-<repo>-<branch>-<date>.md`).

**All findings from custom passes must use the full canonical schema:**

Reporters emit `proposed_severity`. They must NOT emit `final_severity`: that
field is written only by adjudication. Naming it this way makes inheriting a
reporter's claim into the report impossible by construction.
```
finding:
  id: "<source>-<short-id>-<file>:<line>"
  source: "<pass-name>"
  ecosystem: "<anthropic|openai|google|mai>"
  category: "<architecture|security|quality|error-handling|test-gap|debt|complexity>"
  proposed_severity: "<CRITICAL|HIGH|MEDIUM|LOW|INFO>"
  confidence: "<HIGH|MEDIUM|LOW>"
  file: "<relative file path>"
  line: <line number or range, null if not applicable>
  title: "<one-line summary>"
  description: "<detailed explanation>"
  risk: "<concrete consequence>"
  recommendation: "<specific fix>"
  tool_evidence: null
  # --- written by adjudication only; reporters leave these unset ---
  criticality: null      # deterministic: routine|standard|elevated|critical
  final_severity: null   # adjudicator verdict
  adjudication: null     # confirmed|upgraded|downgraded|rejected|unadjudicated|disputed
  adjudicators: []       # which ecosystems ruled, and how each voted
  rationale: null        # why, citing what was read at file:line
```

### Phase 4a: Error Handling Audit

Scan the codebase for error handling anti-patterns using grep-first methodology.

**This pass uses `agent_type="general-purpose"`** because it needs to read error
handling context around matches and reason about whether the pattern is dangerous.
However, it MUST use grep to find candidates first, then read only the surrounding
context (5-10 lines) for each match. Do NOT read entire files.

Use this structured prompt for the sub-agent:

```
You are auditing error handling patterns in this repository. Work efficiently:
use grep to find all exception handling patterns first, then read only 5-10 lines
of context around each match to assess severity.

Repository root: <REPO_PATH>

STEP 1: Find all exception handling patterns (run these grep commands):

# Bare except (CRITICAL)
grep -rn "except:" --include="*.py" <REPO_PATH> | grep -v ".venv\|venv\|__pycache__\|node_modules\|/tests/"

# Except with pass/continue (potential swallow)
grep -rn -A 1 "except.*:" --include="*.py" <REPO_PATH> | grep -B 1 "pass$\|continue$" | grep -v ".venv\|__pycache__\|/tests/"

# Broad except Exception
grep -rn "except Exception" --include="*.py" <REPO_PATH> | grep -v ".venv\|__pycache__\|/tests/" | head -50

# Missing 'from' in re-raises
grep -rn "raise.*Error\|raise.*Exception" --include="*.py" <REPO_PATH> | grep -v "from \|from$" | grep -v ".venv\|__pycache__\|/tests/" | head -30

# from None (intentional cause suppression)
grep -rn "from None" --include="*.py" <REPO_PATH> | grep -v ".venv\|__pycache__"

STEP 2: For each grep match, read ONLY 5-10 lines of context (a line-range read:
view in Copilot, Read with offset and limit in Claude Code).
Assess whether the pattern is actually dangerous based on:
- Is this in state-modifying code? (CRITICAL if swallowed)
- Is this at a boundary (entry point)? (HIGH if missing handler)
- Is this in read-only code? (MEDIUM/LOW)

STEP 3: Check boundary handlers at entry points:
grep -rn "def main\|@app.route\|@click.command\|@router." --include="*.py" <REPO_PATH> | grep -v ".venv\|__pycache__\|/tests/"
For each entry point, check if it has a top-level try/except within 5 lines.

Produce max 15 findings (focus on CRITICAL and HIGH). For each:
severity, file:line, title, description, risk, recommendation.
Focus on source code (not test files).
```

Severity classification for the agent's reference:

**CRITICAL severity:**
- **Bare exception handlers**: `except:` or `catch {}` with no specific type.
  These silently swallow every error including system exits and keyboard interrupts.
- **Swallowed exceptions with side effects**: caught exceptions in code that modifies
  state (DB writes, file operations, API calls) with no logging, re-raise, or
  meaningful handling. Silent state corruption risk.

**HIGH severity:**
- **Missing boundary handlers**: entry points (API endpoints, CLI commands, queue
  consumers, scheduled tasks) with no top-level try/except or error middleware.
  Unhandled exceptions in these locations crash the process or leak stack traces.
- **Incomplete error propagation**: errors caught at an intermediate layer that lose
  the original context. In Python: `raise NewError("msg")` without `from original`.
  In JS: `throw new Error("msg")` discarding the original error.
- **Missing cleanup**: resources acquired in try blocks (file handles, DB connections,
  locks, temp files) without finally blocks or context managers/using statements.

**MEDIUM severity:**
- **Swallowed exceptions (non-state)**: caught exceptions with `pass` or empty body
  in read-only code. Less dangerous but hides bugs.
- **Exception as flow control**: using try/except where a conditional check would be
  clearer and more efficient (e.g., `try: d[key] except KeyError` instead of
  `if key in d`).
- **Inconsistent error types**: same logical error raised as different exception types
  in different modules (e.g., `ValueError` in one place, `RuntimeError` in another
  for the same semantic error).
- **Missing error logging**: caught exceptions that are handled (retried, defaulted)
  but never logged. Hides systemic issues.

**LOW severity:**
- **Silent failures**: functions that return None or empty collections on error
  instead of raising. Only flag if the caller does not check the return value.
- **Overly broad exception types**: `except Exception` where a more specific type
  is clearly appropriate.
- **Redundant try/except**: wrapping code that cannot raise the caught exception type.

For each finding, produce a full canonical finding:
- `id`: "error-handling-<pattern>-<file>:<line>" (e.g., "error-handling-bare-except-src/api.py:42")
- `source`: "error-handling-audit"
- `category`: "error-handling"
- `severity`: per the severity rules above -> write to `proposed_severity`
- `confidence`: HIGH for pattern matches (bare except, missing from), MEDIUM for judgment calls (exception as flow control)
- `file`: exact relative file path
- `line`: exact line number
- `title`: one-line summary (e.g., "Bare except handler swallows all exceptions")
- `description`: what the code does and why it is problematic
- `risk`: concrete consequence (e.g., "KeyboardInterrupt and SystemExit are silently caught, preventing clean shutdown")
- `recommendation`: specific fix (e.g., "Replace `except:` with `except SpecificError:` or at minimum `except Exception:`")

### Phase 4b: Test Gap Analysis

Cross-reference tool scan results (radon CC scores) with code structure to
identify the most dangerous test gaps. Coverage data is not collected (to honor
the read-only contract), so this analysis uses structural heuristics.

**This pass uses `agent_type="explore"`** because it needs fast grep/glob scanning
across many test files for import patterns, not deep reasoning on individual files.
Use this structured prompt:

```
You are analyzing test coverage gaps in a repository using structural heuristics.
Work efficiently: use grep and find commands to scan imports in bulk. Do NOT read
entire test files. Read only the first 30 lines of each test file for imports.

Repository root: <REPO_PATH>

STEP 1: Build inventories (run these commands first):

# All source modules (non-test, non-init Python files)
find <REPO_PATH> -name '*.py' -not -name 'test_*' -not -name '*_test.py' \
  -not -name '__init__.py' -not -name 'conftest.py' \
  -not -path '*/.git/*' -not -path '*/.venv/*' -not -path '*/venv/*' \
  -not -path '*/__pycache__/*' -not -path '*/node_modules/*' \
  | sort

# All test files
find <REPO_PATH> -type f \( -name 'test_*.py' -o -name '*_test.py' \) \
  -not -path '*/.git/*' -not -path '*/.venv/*' -not -path '*/venv/*' \
  | sort

STEP 2: Batch import extraction (DO NOT read files one-by-one):

# Extract all imports from all test files in one command
grep -rn "^from \|^import " --include='test_*.py' --include='*_test.py' <REPO_PATH>/tests/ \
  | grep -v __pycache__ | grep -v .venv

This gives you a complete map of what each test imports.

STEP 3: Match source modules to test coverage:

For each source module path, check if ANY test file imports it (by module name).
A source module is "covered" if at least one test file imports from it.

STEP 4: Find gaps:

Report only modules where NO test file imports from them. For each gap:
- Check if the module has functions with CC >= 11 (from radon data: <PASTE_CC_HOTSPOTS>)
- HIGH severity if CC >= 11 and no test
- MEDIUM severity if no test but low complexity
- LOW if test exists but only partial coverage visible from imports

STEP 5: Quick quality check:

# Tests with no assertions (just pass or assert True)
grep -rn "def test_" --include='test_*.py' <REPO_PATH>/tests/ -A 3 | grep -B 1 "pass$\|assert True"

# Very long test functions (>50 lines between defs)
# Skip this if time is short

Produce findings with: severity, file:line, title, risk, recommendation.
Be conservative: only flag genuinely untested modules, not naming-convention
mismatches.

ADDITIONAL CHECKS (if time permits within 5 min):

6. Untested public API: find modules that export from __init__.py but have no test.
7. Missing integration tests: find CLI/API entry points with no test exercising
   the full call path (grep for @click.command or @app.route, cross-ref with tests).
8. Test quality: already covered in STEP 5 (no-assertion tests).
```

For each finding, produce a full canonical finding:
- `id`: "test-gap-<type>-<file>:<line>" (e.g., "test-gap-high-cc-no-coverage-src/auth.py:15")
- `source`: "test-gap-analysis"
- `category`: "test-gap"
- All other canonical fields populated per the schema above

### Phase 4c: Complexity Deep Dive

Use radon CC scores from Phase 2 plus targeted code reading to identify spaghetti
code and maintainability risks.

**This pass uses `agent_type="general-purpose"`** because it needs to read function
bodies and reason about structure. However, it MUST only read the specific functions
identified by radon (using line-range reads: `view` in Copilot, `Read` with
`offset` and `limit` in Claude Code), not entire files.

Use this structured prompt for the sub-agent:

```
You are doing a complexity deep dive on this repository. Read ONLY the specific
functions listed below (use line-range reads: view in Copilot, Read with offset
and limit in Claude Code). Do NOT read entire files.

Repository root: <REPO_PATH>

RADON HOTSPOTS (top 20 by CC score, from Phase 2):
<PASTE_RADON_TOP_20_HERE>

STEP 1: For each of the top 10 hotspots, read ONLY that function (view, or Read
in Claude Code, with the specific line range). Assess:
- Nesting depth (count max indentation, flag if >= 4)
- Multiple responsibilities (does it do >1 distinct thing?)
- God function indicators (>50 lines, >5 params, >3 data sources)
- Specific refactoring recommendation (not generic advice)

STEP 2: Coupling analysis (use grep, not full-file reads):

# Fan-in: count importers per module
grep -rn "^from \|^import " --include="*.py" <REPO_PATH> | grep -v ".venv\|__pycache__\|node_modules" > /tmp/imports.txt
# Then count how many files import each module

# Circular imports: look for mutual imports between modules
# Check the top fan-in modules for back-imports

STEP 3: Churn analysis (if git available):
git -C <REPO_PATH> log --since="6 months ago" --name-only --pretty=format: | sort | uniq -c | sort -rn | head -20

If git log produces no output, note "churn unavailable" and skip.

STEP 4: Cross-reference: files that are BOTH high-CC AND high-churn are the
worst risks. Flag these as HIGH severity.

Produce a top 10 hotspot table and max 10 findings with:
severity, file:line, CC score, churn count, what makes it complex,
specific refactoring recommendation.
```

**Step 1: Identify complexity hotspots**

From radon output, extract all functions/methods with CC grade C or worse (CC >= 11).
Sort by CC score descending. These are the primary candidates for deep analysis.

If radon was not available (non-Python repo), use AI reasoning to estimate complexity:
read the largest source files (from Phase 1 metrics) and identify functions with
deep nesting, many branches, or long bodies.

**Step 2: Analyze each hotspot**

For each of the top 20 complexity hotspots (or fewer if less exist), read the
function and assess:

- **Nesting depth**: count the maximum indentation level. Flag if >= 4 levels.
- **Multiple responsibilities**: does the function do more than one distinct thing?
  (e.g., validates input AND queries DB AND formats output)
- **Control flow clarity**: are there complex conditional chains, multiple return
  points with side effects, or state machines without clear state transitions?
- **God function indicators**: function length > 50 lines, > 5 parameters,
  accesses > 3 different data sources

**Step 3: Coupling analysis**

Analyze module-level coupling:
- **Fan-in**: how many other modules import this module? High fan-in (> 10)
  indicates a central dependency that is risky to change.
- **Fan-out**: how many modules does this module import? High fan-out (> 10)
  indicates the module depends on too many things.
- **Circular imports**: check for import cycles. Use:
  ```bash
  # For Python
  grep -r "^from \|^import " --include="*.py" . | \
    grep -v node_modules | grep -v .venv | grep -v __pycache__
  ```
  Then analyze the import graph for cycles.
- **God modules**: modules imported by > 20% of other modules in the project.

**Step 4: Maintainability hotspots**

If git history is available, cross-reference complexity with change frequency:

```bash
# Most frequently changed files in last 6 months
git log --since="6 months ago" --name-only --pretty=format: | \
  sort | uniq -c | sort -rn | head -20
```

**Git history fallback:** If `git log` produces no output (shallow clone, no git
history, or very new repo), skip churn analysis entirely and note: "Git history
unavailable or insufficient; churn analysis skipped. Run from a full clone for
richer maintainability insights." Proceed with complexity-only analysis.

Files that are both high-complexity AND high-churn are the most dangerous
maintainability risks. If coverage data is available, files that are also
low-coverage form a triple threat: complex + frequently changed + untested.
Flag these as HIGH severity.

**Step 5: Produce top 10 hotspot table**

Produce a ranked list of the top 10 complexity hotspots with:
- Function/module name
- File path and line range
- CC score (if available from radon; for non-Python, note "estimated by AI")
- Nesting depth
- What makes it complex (specific description)
- Refactoring recommendation (specific, not generic)

For each finding, produce a full canonical finding:
- `id`: "complexity-<type>-<file>:<line>" (e.g., "complexity-god-function-src/utils.py:100")
- `source`: "complexity-deep-dive"
- `category`: "complexity"
- All other canonical fields populated per the schema above

## Phase 5: Adjudication and Report Synthesis

After all phases complete, decide which findings are real, then merge everything
into a single report.

Phases 1 through 4 gather claims. Nothing before this point is a verdict: every
finding arriving here carries a `proposed_severity` from a reporter that was not
required to be right. This phase is where claims become findings.

### Step 5.1: Collect all outputs

Gather:
- Tool scan outputs from Phase 2 (JSON where available, text otherwise)
- Skill outputs from Phase 3 (markdown text per skill)
- Custom pass findings from Phase 4 (canonical finding objects)
- RepoProfile from Phase 1 (stacks, metrics, CI config)
- Tool execution results (which tools ran, which failed, which were skipped)

### Step 5.2: Cluster findings (non-destructive)

Multiple passes may flag the same issue (e.g., bandit and security-review both
find a hardcoded secret, or ruff and code-smell both flag a god class).

**Clustering never deletes.** Corroboration across independent reporters is
evidence, and a merge that discards the losing description destroys it. Group
findings and cross-link them; every member stays addressable.

Clustering rules:
- **Exact match:** same `file + line + category` = same cluster
- **Fuzzy match:** same `file + category` within 10 lines = same cluster
- **Conceptual match:** same `file + same concern` (e.g., "shell.py is dangerous"
  from one source and "shell.py:87 command injection" from another) = same cluster
  when they describe the same underlying risk, even at different granularity
- Promote the richest description to the cluster's representative text
- Record `also_found_by` listing every source and ecosystem that flagged it
- Carry the **highest** `proposed_severity` in the cluster forward as the
  cluster's proposed severity
- Retain every member finding under `cluster_members`; none are dropped
- Only cluster normalized findings; raw markdown sections pass through as-is
- When in doubt, leave findings separate rather than merging distinct issues

Cross-lineage corroboration is a strong signal: when reporters from different
ecosystems independently flag the same line, record that explicitly, because
adjudication weighs it as evidence.

### Step 5.3: Adjudicate findings

This step decides what is real. Nothing downstream may alter a verdict.

**Classify criticality first (deterministic).** For each cluster, compute
criticality as the maximum of proposed severity, path or content sensitivity, and
SAST corroboration, per "Criticality classification" above. No model participates.

**Dispatch adjudicators per the rigor ladder.** Panel size and model weight follow
criticality. Panels draw from different ecosystems. Adjudicators run as subagents
in parallel, through the subagent tool. Frontier weight is `model: "opus"` in
Claude Code, where every panel seat is Anthropic; see "Host Mechanics".

Adjudicator prompt pattern:
```
You are adjudicating a code audit finding. A reporter proposed it; your job is to
decide whether it is real and what severity it actually warrants.

You MUST read the cited file at the cited line before ruling. Do not rely on the
reporter's description. If the citation does not resolve, or the code does not
match the description, that is grounds for rejection.

Given: the finding, its proposed severity, the reporters that flagged it, and any
deterministic tool evidence.

Return:
  verdict: confirmed | upgraded | downgraded | rejected
  final_severity: CRITICAL | HIGH | MEDIUM | LOW | INFO
  rationale: what you read at file:line, and why it does or does not support the
             claim. Quote the relevant code.

Deterministic tool output (bandit, semgrep, detect-secrets) is evidence you do not
overrule. You may explain why a tool hit is a false positive in context, but say so
explicitly rather than silently discarding it.
```

**The read path is not trustworthy for credential-shaped literals.** The
adjudicator seat rests entirely on one promise: the adjudicator opens the cited
file instead of trusting the reporter's description. That promise is void when
the read itself is lossy, and it is lossy in a specific, predictable way.

Tool output layers commonly redact strings that pattern-match as secrets,
replacing them with a mask before the model ever sees them. Correct source such
as a bearer-token f-string is therefore displayed as a hardcoded mask literal.
Reading *harder* does not help, because every read, by every model on the panel,
goes through the same filter. A whole panel can unanimously confirm a HIGH that
does not exist, each member having dutifully "verified" it against the same
corrupted view. This has happened: an audit reported a HIGH for an auth header
that was correct in the source, and every layer of the pipeline behaved exactly
as designed while producing a false finding.

Therefore adjudication runs a **positive, mechanical check** rather than waiting
for someone to notice that a piece of evidence looks suspicious. A trigger that
fires on "this looks credential-shaped" is circular: noticing is precisely the
perception the corrupted read path degrades. If a mask happens to render as
something unremarkable, a judgment-triggered rule never fires at all, and the
failure it exists to catch passes straight through.

**Every finding at CRITICAL or HIGH whose evidence includes the content of a
source line MUST be byte-verified before it can carry a severity.** Run the
check on all of them, not only the ones that look like secrets. This is a
blocking requirement, not a recommendation.

Scope the trigger to literal-content evidence of any kind. A hardcoded IP
address, an internal hostname, a PHI-shaped string, an f-string SQL fragment, a
license key, or a magic constant hits the identical failure, and naming only
credentials leaves all of them ungated. The test is "does this finding turn on
what the string says?", never "does this string look dangerous?".

`repr()` is also redacted and does not work. The reliable approach is to keep
the literal out of the output layer entirely: compare inside the process and
emit only a verdict, so there is nothing for a filter to mask.

```bash
# Preferred. The literal never crosses the output boundary; only the verdict,
# the length, and a truncated digest do, none of which are redactable.
python3 - "$FILE" "$N" "$CLAIMED_LITERAL" <<'PY'
import hashlib, sys
path, n, claim = sys.argv[1], int(sys.argv[2]), sys.argv[3]
line = open(path, encoding="utf-8").readlines()[n - 1].rstrip("\n")
print("MATCH" if claim in line else "MISMATCH")
print("len=%d sha256=%s" % (len(line), hashlib.sha256(line.encode()).hexdigest()[:16]))
PY
```

Two fallbacks survive the filter when the literal itself must be inspected:

```bash
# Hex-encode the line and decode it yourself.
python3 -c "l=open('FILE').readlines()[N-1]; print(l.encode('utf-8').hex())"

# Character-spacing defeats the pattern match.
python3 -c "print(' '.join(open('FILE').readlines()[N-1]))"
```

**Verify that the workaround itself worked.** Hex output is high-entropy and is
therefore a plausible future target for the same redaction filters. If that ever
happens the technique fails silently: the adjudicator reads a masked blob while
believing it read bytes, which is the original failure wearing a disguise. Never
trust an out-of-band read that has not asserted its own round trip.

```bash
# ANCHOR is a short, non-secret substring already known to be on that line: a
# function name, a dict key, an import. If it does not survive the round trip,
# the out-of-band read is compromised too and the finding is unverifiable.
python3 - "$FILE" "$N" "$ANCHOR" <<'PY'
import sys
path, n, anchor = sys.argv[1], int(sys.argv[2]), sys.argv[3]
raw = open(path, "rb").readlines()[n - 1]
decoded = bytes.fromhex(raw.hex()).decode("utf-8")
if anchor not in decoded:
    sys.exit("ROUND-TRIP FAILED: out-of-band read is unreliable for this line")
print(raw.hex())
PY
```

Record the verdict of the comparison in the finding's rationale, along with the
fact that the round trip was asserted. A rationale that says "verified at byte
level" without either is not evidence that anything was verified.

If byte-level confirmation is impossible, the finding is recorded as
**unverifiable** and carries no severity. It goes in the report with that label
rather than being dropped, so the gap stays visible.

Generalize the lesson beyond secrets: when a finding's entire evidence is the
literal content of a string, and the pipeline has any transformation layer
between the file on disk and the model's eyes, verify out-of-band before ruling.
Ask what the instrument does to the sample, not just what the sample appears to
show.

**Merge panel verdicts deterministically.** Arithmetic decides, never a model:
- Any adjudicator confirming a severity: that severity holds (conservative
  escalation). A single confirm outweighs any number of rejections.
- Rejection requires **unanimity**. One dissent keeps the finding alive.
- Final severity is the **highest** severity any adjudicator assigned.
- Panel disagreement sets `adjudication: disputed` and records every vote.

Never resolve a split by dispatching a tie-breaker model. That reintroduces a
single arbiter wearing the costume of a merge step. Splits either resolve by the
arithmetic above or escalate to the user.

**Disputes** are handled per the ladder: annotated at routine and standard,
surfaced prominently at elevated, and at critical the audit **stops and asks the
user** before writing the report.

**Rejected findings are retained**, not deleted. They appear in a report appendix
with the rejecting rationale so the adjudication itself stays auditable. If
adjudicators begin suppressing real findings, that is visible.

**Routine findings** skip adjudication entirely and carry
`adjudication: unadjudicated`. The report labels them as such; the audit does not
claim they were verified.

### Step 5.4: Compute scorecard (deterministic)

Scoring runs on **adjudicated** findings only, using `final_severity`. Findings
rejected by adjudication do not affect scores. Unadjudicated routine findings
(LOW/INFO) contribute only through the MEDIUM-cluster rule, which they cannot
trigger, so in practice they do not move the score.

This step is pure arithmetic. No model assigns or adjusts a score.

Assign a 1-10 score for each dimension using this proportional rubric:

**Scoring formula:**
1. Start at 7 (baseline: no major issues).
2. Subtract 2 per CRITICAL finding in this dimension (minimum score: 1).
3. Subtract 1 per HIGH finding (cap deductions at 4 from HIGH alone).
4. Subtract 0.5 per significant MEDIUM cluster (3+ related MEDIUM findings).
5. Add 1 if the dimension has notable documented strengths (up to max 10).
6. Round to the nearest integer.

**Calibration guidance:**
- 9-10: Exceptional; no HIGH/CRITICAL, proactive practices evident
- 7-8: Healthy; minor issues only, good foundations
- 5-6: Moderate concerns; HIGH findings present but contained
- 3-4: Significant problems; CRITICAL findings or systemic HIGH issues
- 1-2: Severe; multiple unaddressed CRITICAL findings, fundamental gaps

Dimensions and their source data:
- **Architecture**: cto-review output + coupling analysis
- **Code Quality**: code-smell output + ruff findings + radon grades
- **Security**: security-review output + bandit + semgrep + detect-secrets
- **Error Handling**: error handling audit findings
- **Test Coverage**: test gap analysis + coverage data
- **Technical Debt**: tech-debt output + vulture (dead code)
- **Maintainability**: complexity deep dive + maintainability index

Compute an overall health score (0-100) as the average of all dimension scores
multiplied by 10. This is a qualitative summary, not a precise metric.
Round to the nearest integer.

### Step 5.5: Generate the report

Determine the output path. The default is the session files directory:

```
# Copilot: the session folder is provided in <session_context> at
# conversation start.
# Example: /Users/username/.copilot/session-state/<uuid>
SESSION_FOLDER="<session-folder-from-context>"
OUTPUT_DIR="$SESSION_FOLDER/files"
# Claude Code: no session folder is provided; use this line instead.
# OUTPUT_DIR="$HOME/.claude/session-files/$CLAUDE_CODE_SESSION_ID"
mkdir -p "$OUTPUT_DIR"
# Derive filename components
REPO_NAME=$(basename "$(git -C "$TARGET_PATH" rev-parse --show-toplevel 2>/dev/null || echo "$TARGET_PATH")")
BRANCH_RAW=$(git -C "$TARGET_PATH" branch --show-current 2>/dev/null || echo "main")
# Strip prefix (feature/, hotfix/) and take first 2-3 kebab words
BRANCH_SLUG=$(echo "$BRANCH_RAW" | sed 's|^feature/||;s|^hotfix/||;s|^chore/||' | cut -d- -f1-3)
TODAY=$(date +%Y-%m-%d)
OUTPUT_FILE="$OUTPUT_DIR/audit-report-${REPO_NAME}-${BRANCH_SLUG}-${TODAY}.md"
```

If the session folder is not available or not writable, fall back to a temp file
and inform the user where the report was saved.

If the user specified a custom output path during invocation, use that instead
and create parent directories as needed:
```bash
mkdir -p "$(dirname "$OUTPUT_FILE")"
```

Write the report to `$OUTPUT_FILE` using this template:

```markdown
# Code Audit Report: <repo-name>

**Date**: YYYY-MM-DD
**Scope**: <path audited or "full repository">
**Stack**: <detected languages/frameworks, comma-separated>
**Files scanned**: <N> | **Lines of code**: ~<N>

---

## Executive Summary

Overall health score: **<score>/100**

<1-paragraph narrative summarizing the repo's health. Lead with the most important
finding. Be specific, not generic.>

**Top Critical Findings (up to 5):**
1. <most critical finding, one line>
2. <second most critical>
3. <third most critical>

**Top 3 Strengths:**
1. <strongest aspect of the codebase>
2. <second strongest>
3. <third strongest>

**Confidence in this report:**
- Findings adjudicated: <N> of <M> (<N> verified against source by frontier
  models; the remainder were routine-rung and are labeled unadjudicated)
- Reporter ecosystems: <list> | Adjudicator ecosystems: <list>
- Unresolved disputes: <N> (see Disputed Findings)
- Coverage gaps: <uncovered stacks and excluded paths, or "none">

<State this honestly. A reader deciding whether to act on a CRITICAL needs to know
whether a model verified it or merely asserted it.>

---

## Scorecard

| Dimension          | Score | Key Finding                    |
|--------------------|-------|--------------------------------|
| Architecture       | X/10  | <one-line summary>             |
| Code Quality       | X/10  | <one-line summary>             |
| Security           | X/10  | <one-line summary>             |
| Error Handling     | X/10  | <one-line summary>             |
| Test Coverage      | X/10  | <one-line summary>             |
| Technical Debt     | X/10  | <one-line summary>             |
| Maintainability    | X/10  | <one-line summary>             |

---

## Findings by Severity

All severities below are **final severities set by adjudication**, not the
severities proposed by the reporting pass. Findings marked *unadjudicated* were
routine-rung and passed through without verification.

### CRITICAL (fix immediately)

<list all CRITICAL findings, each with:>

**[FINDING-ID] <title>**
- **Location**: `<file>:<line>`
- **Issue**: <specific description>
- **Risk**: <concrete consequence>
- **Fix**: <specific remediation>
- **Reported by**: <passes and ecosystems that flagged it>
- **Adjudication**: <confirmed | upgraded from X | downgraded from X | disputed>
  by <N> adjudicators across <ecosystems>
- **Rationale**: <what the adjudicators read at file:line>

### HIGH (fix soon)
<same format>

### MEDIUM (plan to address)
<same format>

### LOW (nice to have)
<same format>

### INFO (observations)
<same format>

---

## Disputed Findings

<Findings where adjudicators split. Both positions are recorded; neither is
resolved by averaging or by a tie-breaker model. Conservative escalation means
these appear at the highest severity any adjudicator assigned.>

**[FINDING-ID] <title>** - `<file>:<line>`
- **Position A** (<ecosystem>): <verdict + severity> - <rationale>
- **Position B** (<ecosystem>): <verdict + severity> - <rationale>
- **Carried as**: <severity> (highest assigned)

<If empty: "No adjudicator disagreements.">

<If any dispute was criticality `critical`, the audit stopped and asked the user
before this report was written. Record the user's decision here.>

---

## Architecture Analysis

<Insert cto-review output here, edited for consistency with the rest of the report.
Include: architecture decisions, scaling readiness table, dependency analysis.>

---

## Security Analysis

<Insert security-review output + SAST tool findings. Group by vulnerability type.
Include file:line citations for every finding.>

---

## Code Quality and Complexity

<Insert code-smell output + radon metrics.>

### Complexity Hotspots

| Rank | Function | File | CC Score | Nesting | Recommendation |
|------|----------|------|----------|---------|----------------|
| 1    |          |      |          |         |                |
| ...  |          |      |          |         |                |

---

## Error Handling

<Insert error handling audit findings, grouped by severity.>

---

## Test Coverage Gaps

<Insert test gap analysis. If coverage data available, include coverage percentage.
Otherwise note "structural heuristics only.">

---

## Technical Debt Inventory

<Insert tech-debt output. Include debt score if available.>

---

## Appendix: Rejected Findings

<Findings that reporters raised and adjudication rejected. Retained so the
adjudication itself is auditable: if adjudicators start suppressing real issues,
that pattern is visible here rather than invisible.>

| ID | File:line | Reported by | Proposed | Rejection rationale |
|----|-----------|-------------|----------|---------------------|
| | | | | |

<If empty: "No findings were rejected.">

---

## Appendix: Coverage

**Stacks detected**: <list>
**Uncovered stacks**: <stacks present in the file census with no tooling, or
"none">
**Paths excluded**: <list, with reason>

<Anything the audit did not examine belongs here. A clean report over a partial
scan is misleading unless the gaps are stated.>

---

## Appendix: Tool Scan Results

<Summary table of each tool that ran:>

| Tool | Status | Findings | Notes |
|------|--------|----------|-------|
| ruff | OK | N violations | |
| bandit | OK | N findings | |
| radon | OK | N functions CC >= C | |
| ... | | | |

---

## Methodology

This audit uses a reporter/adjudicator model with proportional rigor.

**Reporters** (Phases 3 and 4) are read-only and propose findings; they never set
final severity. Reporter passes are spread across model ecosystems so that no
single training lineage determines what gets noticed, and the security pass is
doubled across two ecosystems.

**Adjudicators** (Phase 5) are frontier models that read the cited source before
ruling. Panel size scales with a deterministically computed criticality, so a
LOW finding in a test fixture does not cost what a CRITICAL in an auth path does.

**No model has the final say.** Panel verdicts merge by conservative arithmetic:
any confirmation holds, rejection requires unanimity, and the highest assigned
severity carries. Deterministic tool output is ground truth no model overrules.
Splits at critical criticality escalate to the user rather than to a tie-breaker
model.

**Audit performed**: YYYY-MM-DD
**Total scan time**: <duration from Phase 1 start to Phase 5 completion>
**Phases executed**: 1 (Recon), 2 (Tool Scans), 3 (AI Reasoning), 4 (Custom Passes), 5 (Adjudication and Report)
**Tools used**: <list of tools that ran successfully>
**Skills used**: <list of skills that ran>
**Ecosystems used**: <reporter ecosystems> / <adjudicator ecosystems>
**Skipped**: <list of tools/skills that were skipped, with reason>
**Total findings**: N adjudicated (X critical, Y high, Z medium, W low, V info)
**Rejected**: N findings rejected by adjudication (see appendix)
**Unadjudicated**: N routine-rung findings passed through without verification
**Clustered**: N findings grouped from multiple sources (none discarded)
```

### Step 5.6: Verification checklist

Before presenting the report, verify quality:

1. **All template sections have content.** No empty placeholders, no "TODO" markers.
   If a section has no findings, write "No findings in this dimension" explicitly.
2. **Scorecard math is consistent.** Re-check each score against the rubric formula.
   Each CRITICAL finding cited in the Findings section should be reflected in its
   dimension's score deduction.
3. **Every CRITICAL finding appears in both places:** the Findings by Severity section
   AND the Executive Summary's "Top Critical Findings."
4. **Methodology section is complete:** lists all tools/skills that ran, which failed,
   which were skipped, and why.
5. **Report file exists and is >1KB.** If the write failed, retry once.
6. **No raw JSON or tool output leaked into the report body.** All findings should
   be in human-readable format.
7. **No finding carries a reporter's proposed severity into the report.** Every
   finding in Findings by Severity must have either `adjudication` set or an
   explicit *unadjudicated* label. Any finding whose `final_severity` is unset
   and is not labeled unadjudicated is a pipeline bug: adjudicate it before
   presenting.
8. **Rejected findings appear in the appendix with rationale.** A rejection with
   no rationale is indistinguishable from a finding that was silently dropped.
9. **Coverage appendix is honest.** Uncovered stacks and excluded paths are
   listed. If the file census showed source the audit did not examine, say so.
10. **Every adjudicated CRITICAL cites what was read.** An adjudicator that
   confirmed a CRITICAL without quoting the source did not do its job; send it
   back rather than shipping an unverified CRITICAL.
11. **Every CRITICAL and HIGH resting on literal string content was
   byte-verified.** The check is mechanical and runs on all of them, not only
   the credential-shaped ones: deciding which literals "look suspicious" relies
   on the same perception a corrupted read path degrades, so a
   judgment-triggered gate cannot catch the case it exists for. The rationale
   must record the verdict of an out-of-band comparison, and that comparison
   must itself have asserted its round trip. Anything unconfirmed is labeled
   *unverifiable* and carries no severity. A panel agreeing on a masked literal
   is not evidence; they may all be reading the same corrupted view.

If any check fails, fix it before presenting.

### Step 5.7: Present the report

After writing the report:

> "Audit complete. Report saved to `$OUTPUT_FILE`.
>
> **Health Score: X/100**
>
> Summary: <2-3 sentence overview of key findings>
>
> Would you like me to walk through any section in detail?"

### Step 5.8: Cleanup

Remove the temporary audit venv:

```bash
rm -rf "$AUDIT_VENV"
```
