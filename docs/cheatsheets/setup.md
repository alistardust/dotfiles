# setup.sh

Run from `~/dotfiles`. Every section is safe to re-run: each checks before it
changes anything.

## Running

| Command | Action |
|---------|--------|
| `./setup.sh` | All default sections for this platform |
| `./setup.sh --only zsh vim` | Only the listed sections |
| `./setup.sh --skip packages fonts` | Everything except the listed sections |
| `./setup.sh --dry-run --only tmux` | Print what would change, change nothing |
| `./setup.sh --verify` | Check every section's end state (the test suite) |
| `./setup.sh --verify --only zsh` | Check one section |
| `./setup.sh --https` | Clone over HTTPS, for a machine without GitHub SSH keys |
| `./setup.sh --help` | Flags and the section list |

## Opt-in extras

Off by default. Add the flag to a normal run, or use `--all` for everything.

| Flag | Adds |
|------|------|
| `--claude` | Claude Code CLI, its instructions and skills |
| `--copilot` | GitHub Copilot CLI |
| `--chatgpt` | OpenAI Codex CLI |
| `--shellgpt` | ShellGPT |
| `--google-workspace` | Google Workspace MCP server |
| `--docker` | Docker: Colima on macOS, Docker Engine on Linux |
| `--skills-work` / `--skills-home` | Copilot skill sets for the work / home profile |

## Sections

`packages gnubin fonts tmux zsh vim alacritty wsl python cloud_tools docker
keyd auto_cpufreq ddcutil copilot claude chatgpt shellgpt google_workspace
copilot_skills`

Platform limits: `gnubin` is macOS only, `wsl` is WSL2 only, and `keyd` and
`auto_cpufreq` are Linux bare metal only.

## Common jobs

| Goal | Command |
|------|---------|
| New machine | `git clone git@github.com:alistardust/dotfiles.git ~/dotfiles && cd ~/dotfiles && ./setup.sh` |
| WSL2 | `./setup.sh --skip alacritty` (Windows Terminal is the GUI there) |
| Refresh the instructions and skills after a repo change | `./setup.sh --only claude` |
| Add a package | Edit the list for the platform (`brew_packages.txt`, `apt-packages.txt`, `dnf-packages.txt`, `pacman-packages.txt`), then `./setup.sh --only packages` |
