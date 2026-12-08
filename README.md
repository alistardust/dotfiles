# dotfiles

Personal developer environment bootstrap for macOS, Ubuntu/Debian, Arch Linux,
RHEL/Fedora, and WSL2 on Windows. Gets a new machine to a consistent, productive
state with a single command.

Keys and commands for everything set up here: [CHEATSHEET.md](CHEATSHEET.md)
(one page), with full per-tool sheets in [docs/cheatsheets/](docs/cheatsheets/).

## Quick Start

```bash
git clone git@github.com:alistardust/dotfiles.git ~/dotfiles
cd ~/dotfiles
./setup.sh
```

For WSL2 on Windows, include the WSL-specific setup:

```bash
./setup.sh --skip alacritty   # Windows Terminal is your GUI emulator on WSL2; no need to install Alacritty inside WSL
```

## What `setup.sh` Does

Setup is divided into independent sections. By default all sections run on the
current platform. Exceptions: `gnubin` runs on macOS only, `wsl` on WSL2 only,
`keyd` and `auto_cpufreq` are Linux bare-metal only, and `copilot`, `claude`,
`chatgpt`, `shellgpt`, `google_workspace`, `docker`, and `copilot_skills` are opt-in.

| Section | What it sets up |
|---------|----------------|
| `packages` | Homebrew (macOS), apt, dnf/yum, or pacman packages from the relevant package list, including Go; `gh` comes from GitHub's own apt/yum repo on Debian and RHEL-family distros. `~/go/bin` is added to PATH by the `zsh` section |
| `gnubin` | *(macOS only)* Symlinks all GNU tool binaries into `~/.gnubin` so they shadow BSD tools |
| `fonts` | Powerline fonts cloned and installed *(skipped on Arch — fonts managed via pacman)* |
| `tmux` | [gpakosz/.tmux](https://github.com/gpakosz/.tmux) framework, symlinked config, customisations applied to `~/.tmux.conf.local` |
| `zsh` | Oh My Zsh (non-interactive install), zsh-syntax-highlighting plugin, agnoster theme, dotfiles customisation block appended to `~/.zshrc` |
| `vim` | [alistardust/.vim](https://github.com/alistardust/.vim) on the `Divine` branch, submodules initialised, `.vimrc` symlinked; `.vimrc.local` copied (not symlinked — it's machine-specific and patched by the WSL section) |
| `alacritty` | Alacritty terminal installed, config symlinked from `terminal_configs/alacritty.toml`, man page, terminfo, and zsh completions set up |
| `wsl` | *(WSL2 only)* `wslu`, `win32yank.exe`, `/etc/wsl.conf`, clipboard + true-color patches to `~/.tmux.conf.local` and `~/.vimrc.local` |
| `python` | `uv`, `uv-virtualenvwrapper`, a base virtualenv at `~/.venvs/base` pinned to Python 3.14 (uv downloads it if needed; an existing venv on another version gets a warning, not a rebuild), and a preinstalled package set for local scripting/research |
| `cloud_tools` | `gcloud`, `gke-gcloud-auth-plugin`, `kubectl`, `helm`, and `tfenv`. macOS gets them from Homebrew (this section adds the plugin via `gcloud components`). Debian/Ubuntu and RHEL-compatible distros use Google's apt/yum repo; Fedora and Arch use Google's SDK tarball in `~/google-cloud-sdk`. Helm comes from the official `get-helm-4` script (pacman on Arch); tfenv is cloned to `~/.tfenv` and linked into `~/.local/bin` |
| `keyd` | *(Linux only)* Installs and enables [keyd](https://github.com/rvaiya/keyd); deploys `configs/keyd.conf` which remaps Meta+C/V/X/Z/A to Ctrl equivalents system-wide for Mac-like muscle memory |
| `copilot` | *(opt-in)* GitHub Copilot CLI installed, global instructions bootstrapped to `~/.copilot/copilot-instructions.md`, model preference written to `~/.copilot/settings.json`; [Superpowers](https://github.com/obra/superpowers) skills installed via [DwainTR/superpowers-copilot](https://github.com/DwainTR/superpowers-copilot) |
| `claude` | *(opt-in)* [Claude Code](https://claude.ai/code) CLI installed, global coding standards bootstrapped to `~/.claude/CLAUDE.md`; [gstack](https://github.com/garrytan/gstack) virtual engineering team installed (requires [Bun](https://bun.sh)) |
| `chatgpt` | *(opt-in)* Official OpenAI Codex CLI installed via npm (`codex` command), global instructions bootstrapped to `~/.codex/AGENTS.md`; gstack skills registered with Codex |
| `shellgpt` | *(opt-in)* Unofficial open-source ShellGPT installed via `uv tool install shell-gpt` (`sgpt` command, requires `OPENAI_API_KEY`) |
| `google_workspace` | *(opt-in)* Google Workspace MCP server for Docs/Sheets/Drive integration |
| `docker` | *(opt-in)* macOS: Colima with the Homebrew `docker` CLI and compose/buildx plugins, started at login via `brew services` (no Docker Desktop licence needed). Linux: Docker Engine from Docker's official repo (pacman on Arch), daemon enabled under systemd, and you added to the `docker` group, which is root-equivalent |
| `copilot_skills` | *(opt-in)* Installs Copilot CLI skills from shared, work, home, and local (repo-shipped) skill sets; requires `--skills-work` or `--skills-home` profile flag |
| `auto_cpufreq` | *(Linux bare-metal only)* Installs and enables [auto-cpufreq](https://github.com/AdnanHodzic/auto-cpufreq) for CPU frequency/governor management |
| `ddcutil` | Monitor input-switching aliases via DDC/CI (`ddcutil` on Linux, `m1ddc` on macOS); see Monitor Setup in copilot-instructions |

### Selective Runs

```bash
./setup.sh --only zsh vim          # run only the listed sections
./setup.sh --skip packages fonts   # skip listed sections, run the rest
./setup.sh --copilot               # standard run + copilot
./setup.sh --claude                # standard run + Claude Code
./setup.sh --chatgpt               # standard run + OpenAI Codex CLI
./setup.sh --shellgpt              # standard run + ShellGPT
./setup.sh --google-workspace      # standard run + Google Workspace MCP
./setup.sh --docker                # standard run + Docker (Colima on macOS)
./setup.sh --all                   # everything, including all AI CLIs and MCP servers
./setup.sh --help
```

## Shell & Terminal

- **Shell:** Zsh + [Oh My Zsh](https://ohmyz.sh), `agnoster` theme
- **Prompt:** user@host context suppressed (`prompt_context(){}`) — clean prompt
- **Plugin:** `zsh-syntax-highlighting`
- **Terminal (macOS/Linux):** [Alacritty](https://github.com/alacritty/alacritty)
- **Terminal (WSL2/Windows):** Windows Terminal with matching color scheme
- **Font:** MesloLGM Nerd Font, 13.5pt bold
- **Color scheme:** Black background, white foreground — defined in `terminal_configs/`

### `.zshrc` Customisations

Setup appends a guarded block (`# >>> dotfiles customizations <<<`) rather than
replacing the whole file, so Oh My Zsh updates on new machines don't break anything.

Included: PATH setup (Homebrew + `~/.gnubin` on macOS), editor selection (nvim
locally / vim over SSH), pyenv, fzf, kubectl/helm completions (loaded only when
the tool is present), GPG TTY, tmux auto-attach.

## tmux

Uses [gpakosz/.tmux](https://github.com/gpakosz/.tmux) as the base.

Customisations applied to `~/.tmux.conf.local` by setup:

| Setting | Value |
|---------|-------|
| Prefix | `C-a` (sole prefix; `C-b` unbound so it passes through to remote/nested tmux) |
| Mouse | Enabled |
| OS clipboard copy | Enabled |
| Separators | Powerline Nerd Font (`\uE0B0`–`\uE0B3`) |
| `a` | Last window |
| `n` | Next window |

On WSL2, copy-mode bindings are additionally wired to `win32yank.exe` and true-color
passthrough is configured.

## Vim

Uses [alistardust/.vim](https://github.com/alistardust/.vim) (`Divine` branch) with
[Pathogen](https://github.com/tpope/vim-pathogen) for plugin management.

Key plugins: `airline`, `fzf` + `fzf.vim`, `fugitive`, `nerdtree`, `nerdtree-git`,
`tagbar`, `undotree`, `signify`, `vimux`, `vim-tmux-focus-events`, `easymotion`,
`supertab`, `surround`, `unimpaired`, and more.

On WSL2, `~/.vimrc.local` is patched with `termguicolors` and a `win32yank`
clipboard provider.

## Package Lists

| File | Platform |
|------|----------|
| `brew_packages.txt` | macOS (Homebrew) |
| `apt-packages.txt` | Ubuntu / Debian |
| `dnf-packages.txt` | RHEL / Fedora / CentOS |
| `pacman-packages.txt` | Arch Linux |

## Terminal Configs

```
terminal_configs/
├── alacritty.toml              # Alacritty config (symlinked to ~/.config/alacritty/)
├── colors_and_fonts.txt        # Reference ANSI color values and font name
├── iterm2.itermcolors          # iTerm2 color preset (matching scheme)
├── my_presets.itermcolors      # Additional iTerm2 presets
└── windows-terminal-settings.json  # Windows Terminal color scheme + font (WSL2)
```

### WSL2 / Windows Terminal

Import `terminal_configs/windows-terminal-settings.json` into Windows Terminal:
**Settings → Open JSON file**, then merge the `"schemes"` entry and `"profiles.defaults"` block.

Copy `wslconfig.template` to `%USERPROFILE%\.wslconfig` on Windows and adjust
`memory`/`processors` for your machine, then run `wsl --shutdown` from PowerShell.

## Utility Scripts

| Script | Description |
|--------|-------------|
| `scripts/clean_python_cache` | Recursively remove `.pyc` files and `__pycache__` directories from the current directory |
| `scripts/resume-tailor` | Tailor a resume to a specific job posting using a local LLM; outputs md, html, pdf, docx, txt |

### resume-tailor

Accepts a base resume (markdown) and a job posting, uses an LLM to analyze the
role and produce a tailored version, then outputs in multiple formats.

```bash
resume-tailor https://example.com/job-posting    # scrape URL
resume-tailor ./posting.txt                      # from file
resume-tailor -                                  # paste, Ctrl+D when done
resume-tailor -n "company-role" <source>         # custom output filename
resume-tailor -f md,pdf <source>                 # specific formats only
```

**Requirements:** Ollama running locally with a model available (default:
`qwen2.5:32b`). Falls back to Anthropic or OpenAI API if keys are set.

**Configuration (environment variables):**

| Variable | Default | Description |
|----------|---------|-------------|
| `RESUME_TAILOR_MODEL` | `qwen2.5:32b` | Ollama model to use |
| `RESUME_TAILOR_BACKEND` | *(auto-detect)* | Force backend: `ollama`, `anthropic`, `openai` |
| `OLLAMA_HOST` | `http://localhost:11434` | Ollama API endpoint |

**Output directory:** `~/Documents/agent-output/tailored/`

**Setup:** Symlinked to `~/.local/bin/resume-tailor` (on PATH). Dependencies are
managed automatically via `uv run --script` inline metadata on first invocation.

## KDE Plasma (Linux)

### Mac-like Key Shortcuts

The `keyd` section installs a system-level key remapping daemon. `configs/keyd.conf`
maps Meta (Super/Windows key, the Linux equivalent of ⌘) as follows:

| Shortcut | Action |
|----------|--------|
| `Meta+C` | Copy |
| `Meta+V` | Paste |
| `Meta+X` | Cut |
| `Meta+Z` | Undo |
| `Meta+A` | Select all |

All other Meta+key combinations (Meta alone, Meta+Space, Meta+Tab, Meta+D, etc.)
pass through unchanged so KDE system shortcuts continue to work.

> **After first install:** log out and back in for the `keyd` group membership
> to take effect.

### Virtual Desktops / Spaces

[MACsimize6](https://github.com/Ubiquitine/MACsimize6) is a KWin script, installed
by hand (setup does not install it). Fullscreening or maximising a window
automatically moves it to its own dedicated virtual desktop (macOS Spaces
behaviour); restoring the window returns it to the main desktop and removes the
temporary one.

Desktop switching shortcuts:

| Shortcut | Action |
|----------|--------|
| `Meta+Ctrl+←` / `→` | Switch to adjacent desktop |
| `Ctrl+F1` / `F2` / `F3` / `F4` | Jump directly to desktop 1–4 |
| `Meta+W` | Overview — all windows and desktops (like Mission Control) |
| `Meta+F9` / `Ctrl+F9` | Exposé — windows on current desktop |
| `Meta+F10` / `Ctrl+F10` | Exposé — windows across all desktops |

### Per-Monitor Desktops (Plasma 6.7+)

KDE Plasma 6.7 (scheduled June 2026) adds **independent virtual desktops per
monitor** — each display can show a different desktop simultaneously, matching
macOS Spaces behaviour across multiple screens. The feature is Wayland-only
(no X11 support). Once Plasma 6.7 is available via pacman on CachyOS, enable it
in **System Settings → Display & Monitor → Virtual Desktops → Per-screen virtual desktops**.

## Claude Code

Run setup with `--claude` to install the Claude Code CLI and bootstrap global coding
standards to `~/.claude/CLAUDE.md`. Also installs [gstack](https://github.com/garrytan/gstack)
— a virtual 23-person engineering team (CEO review, design, QA, security, release) invoked
via slash commands — which requires [Bun](https://bun.sh).

```bash
./setup.sh --only claude
# then:
claude
# inside Claude Code, to install Superpowers:
/plugin install superpowers@claude-plugins-official --global
```

To use gstack: `/plan-ceo-review`, `/review`, `/qa`, `/ship`, `/browse`, and more.
Run `ls ~/.claude/skills/gstack/` to see all available skills.

## GitHub Copilot CLI

Run setup with `--copilot` to install the CLI, bootstrap
`~/.copilot/copilot-instructions.md` with assistant/user preferences plus
coding and quality rules, and write `~/.copilot/settings.json` with the
preferred model. Also installs [Superpowers](https://github.com/obra/superpowers)
(TDD, brainstorming, subagent-driven development, code review) via the
[DwainTR community fork](https://github.com/DwainTR/superpowers-copilot).

```bash
./setup.sh --only copilot
# then:
copilot /login
```

<details>
<summary>Sample <code>~/.copilot/copilot-instructions.md</code></summary>

```markdown
# Global Copilot Instructions

## User Preference

- The user's name is Alice (Ali). Use she/her pronouns when referring to her.

## Model Preference

- Prefer Anthropic (Claude) models over OpenAI models when a choice is available.
- Default to Claude Sonnet for standard tasks; use Claude Opus for complex, multi-step reasoning.

## Quality Rules

- Prioritize accuracy over speed.
- Never guess. Only provide answers that can be verified.
- Base answers on the latest stable version of the technology being discussed.
- Perform an adversarial review on all code: actively seek edge cases, failure modes, and security issues.
- Always trace through code against multiple input scenarios before declaring it correct.

---

## Naming Conventions (Universal)

Variable, function, and class names describe **what the thing IS** — never what content
it relates to, what project it belongs to, or what it came from.

| ✓ | ✗ | Rule |
|---|---|---|
| `const siteData` | `const ARP` | No project acronyms as variable names |
| `user_count` | `n` | No single-letter names (except `i`/`j` loop counters) |
| `is_active` | `flag` | Booleans use question form: `is_`, `has_`, `can_` |
| `get_user()` | `doThing()` | Functions are verb phrases |
| `MAX_RETRIES` | `3` | No magic numbers — name the constant |
| `PaymentProcessor` | `Processor` | Classes are specific noun phrases |

- Never shadow built-ins (`list`, `id`, `type`, `input`, `filter`, `map`)
- Only well-known abbreviations: `id`, `url`, `db`, `http`. Never invent new ones.
- Negative booleans (`is_not_valid`) — invert: use `is_invalid` instead.

---

## Error Handling (Universal)

- **Fail fast and loudly.** A crash immediately is better than silent data corruption hours later.
- **Never swallow exceptions silently.** A bare `except: pass` or empty `catch {}` is almost always
  a bug. If you must suppress, log it and document why.
- **Always chain exceptions** (Python): `raise AppError("context") from original_error`
- **Handle errors at the layer that can meaningfully respond.** Do not catch what you cannot handle.
- Distinguish: programmer errors (bugs — let crash); operational errors (retry+alert);
  user input errors (validate early, return clear message).

---

## Logging (Universal)

- Use **structured logging** (JSON or key-value). Never build log strings with
  f-strings/interpolation in production code.
- **Never log** passwords, tokens, API keys, secrets, or PII at any log level.
- Log levels: `DEBUG` (dev only), `INFO` (normal ops), `WARNING` (unexpected but handled),
  `ERROR` (operation failed), `CRITICAL` (service impaired).
- Include a correlation/request ID on every log line in a request context.
- Python: use `structlog`. Node: use `pino`.

---

## Security — Absolute Blockers

- ❌ `eval()`, `exec()`, or equivalent with any external or user-supplied input
- ❌ `subprocess(..., shell=True)` with any variable content — always pass argument lists
- ❌ SQL built by string formatting/concatenation — always use parameterized queries
- ❌ `pickle.loads()` / `pickle.load()` on any external data
- ❌ `yaml.load()` — always use `yaml.safe_load()`
- ❌ Hardcoded API keys, passwords, tokens, or credentials anywhere in source code
- ❌ `.env` files with real secrets committed to any repo
- ❌ PII, passwords, or tokens in log output at any level
- ❌ `random` for any security purpose — use `secrets` (Python) or `crypto.randomBytes` (Node)
- ❌ MD5 or SHA-1 for any security purpose — use SHA-256+
- ❌ Home-rolled cryptography — use `cryptography`, `passlib`, or `bcrypt`
- ❌ `innerHTML` with any unsanitized content in JavaScript (XSS)

---

## Function and Code Design (Universal)

- **Single Responsibility:** one function does one thing, completely.
- Size target: ≤40 lines per function.
- Max 3–4 arguments. Group related args into a data class or config object beyond that.
- Prefer **pure functions** where possible.
- **Command–Query Separation:** a function either returns a value OR changes state.
- Comment *why*, not *what*.
- TODO comments must include an owner and a ticket: `# TODO(alice): remove after migration — PROJ-1234`

---

## Architecture Principles (Universal)

- Business logic lives in a service/domain layer — not in API handlers or DB queries.
- DB queries never live in business logic — use a repository pattern.
- Import direction: presentation → service → domain → infrastructure (inward only).
- **Fail-secure defaults:** new features default to off/denied.
- **YAGNI / KISS / DRY** — avoid premature abstraction; flat > nested; one authoritative source.
- **Dependency Inversion:** depend on abstractions, not concrete implementations.

---

## Testing (Universal)

- Test **behaviour**, not implementation.
- Test names must be sentences: `test_create_user_with_duplicate_email_raises_conflict_error`
- **Arrange–Act–Assert** structure. One logical assertion per test.
- Tests must be **deterministic and isolated**.
- 80% line coverage is a floor, not a goal.

---

## Git Hygiene (Universal)

- Conventional Commits: `<type>[scope]: <description>` (imperative, ≤72 chars)
- **Atomic commits:** one logical change per commit; every commit must pass tests.
- Never force-push to `main` or any shared branch.
- PRs target ≤400 lines changed.
- Branch naming: `feature/ID-description`, `fix/ID-description`, `chore/description`

---

## Python Standards

- Black (line-length=88), Ruff, mypy --strict, pytest, uv, Google-style docstrings.
- Python 3.10+ syntax: `X | None`, `list[str]`, `X | Y`.
- `pathlib.Path` not `os.path`; `secrets` not `random`; f-strings; `x is None`.

---

## JavaScript / Web Standards

- `const` by default; `let` only when reassigning; `var` forbidden.
- ESLint + Prettier. ESM only. `aria-label` on all interactive elements.
- No `innerHTML` with unsanitized content. No inline event handlers.

---

## Approval

The assistant must ask directly and wait for a clear yes before acting.

Any clear agreement counts, in any wording (`yes`, `sure`, `ok`, `go ahead`,
`sounds good`). Ask again only if the reply is unclear, sets a condition, or
changes what was asked.

One approval request at a time; each must be one complete logical change set.

---

## AI Instruction File Best Practices

- Hard constraints first. Bullets over prose. State the *why*.
- Repo-level rules in `.github/copilot-instructions.md`; global rules here.
- Never include secrets, PII, or project-sensitive content.
```

</details>

## OpenAI Codex CLI

Run setup with `--chatgpt` to install the official OpenAI Codex CLI, bootstrap
`~/.codex/AGENTS.md` with coding and quality rules, and register gstack skills
with Codex. gstack is cloned to `~/.claude/skills/gstack` if not already present
(requires Bun). Superpowers for Codex is installed interactively.

```bash
./setup.sh --only chatgpt
# then:
codex
# inside Codex, to install Superpowers:
/plugins   # search for 'superpowers'
```

## ShellGPT

Run setup with `--shellgpt` to install the open-source ShellGPT CLI for more
general chat-style terminal use.

```bash
./setup.sh --only shellgpt
export OPENAI_API_KEY="your-api-key"
sgpt "summarize this article"
```

## Supported Platforms

| Platform | Package manager | Notes |
|----------|----------------|-------|
| macOS (Apple Silicon + Intel) | Homebrew | Full support, GNU tools symlinked |
| Ubuntu / Debian | apt | Full support |
| RHEL / Fedora / CentOS | dnf / yum | Full support |
| Arch Linux | pacman | Full support |
| WSL2 (Ubuntu 24.04 recommended) | apt | Full support + WSL section |
| WSL1 | — | Not supported — use WSL2 |
