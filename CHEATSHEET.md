# Cheat sheet

The keys used most, on one page. Each heading links to the full sheet in
`docs/cheatsheets/`. Read any of them in the terminal with `glow`, for example
`glow ~/dotfiles/CHEATSHEET.md`.

## [tmux](docs/cheatsheets/tmux.md) (prefix `C-a`)

| Key | Action | Key | Action |
|-----|--------|-----|--------|
| `c` | New window | `-` / `_` | Split below / right |
| `a` | Last window | `h` `j` `k` `l` | Move between panes |
| `n` / `C-h` | Next / previous window | `H` `J` `K` `L` | Resize pane |
| `1` to `9` | Go to window | `z` | Zoom pane |
| `,` | Rename window | `x` | Kill pane |
| `s` / `w` | Pick session / window | `[` | Copy mode (`v`, then `y` to clipboard) |
| `d` | Detach | `y` | Buffer to clipboard |
| `r` | Reload config | `?` | All keys |

## [zsh](docs/cheatsheets/zsh.md)

| Command | Action | Command | Action |
|---------|--------|---------|--------|
| `gst` | `git status` | `C-r` | Fuzzy history search |
| `gaa` | `git add --all` | `workon <venv>` | Activate a virtualenv |
| `gcmsg "..."` | `git commit -m` | `mkvirtualenv <name>` | New virtualenv |
| `gp` / `gl` | Push / pull | `deactivate` | Leave it |
| `glog` | Graph log | `gswc <branch>` | New branch |

## [Vim](docs/cheatsheets/vim.md) (leader `,`)

| Key | Action | Key | Action |
|-----|--------|-----|--------|
| `jk` | Exit insert | `C-n` | NERDTree |
| `,w` / `,q` | Save / quit | `m a` / `m c` (tree) | New file / copy file |
| `U` | Redo | `,gs` | Git status |
| `,y` / `,p` | Clipboard yank / paste | `Space` | Toggle fold |
| `,<Space>` | Clear highlights | `0V]}kd` | Delete to end of JSON block |

## [Cloud tools](docs/cheatsheets/cloud-tools.md) and [Docker](docs/cheatsheets/docker.md)

| Command | Action |
|---------|--------|
| `gcloud config set project <id>` | Switch GCP project |
| `gcloud container clusters get-credentials <name> --location <loc>` | Add a GKE cluster |
| `kubectl config use-context <name>` | Switch cluster |
| `tfenv use <version>` | Switch Terraform version |
| `docker run --rm hello-world` | Check Docker works |
| `colima status` | Check the macOS Docker VM |

## [Monitors](docs/cheatsheets/monitors.md)

`mon-mac` and `mon-linux` move both monitors; `mon-status` shows where they are.

## [setup.sh](docs/cheatsheets/setup.md)

| Command | Action |
|---------|--------|
| `./setup.sh --only <section>` | Run one section |
| `./setup.sh --dry-run --only <section>` | Preview it |
| `./setup.sh --verify` | Check everything |
| `./setup.sh --docker` / `--claude` / `--all` | Include opt-in extras |

More: [Linux desktop and keyd](docs/cheatsheets/linux-desktop.md),
[scripts and tools](docs/cheatsheets/scripts.md).
