# zsh

Oh My Zsh with the `agnoster` theme and the `git` and
`zsh-syntax-highlighting` plugins. The `zsh` section appends guarded blocks
to `~/.zshrc` (`# >>> dotfiles ... <<<`) instead of replacing the file.

## What the dotfiles blocks give you

| Thing | Behaviour |
|-------|-----------|
| `C-r` | Fuzzy history search (fzf) |
| `C-t` | Fuzzy-pick files and paste their paths (fzf) |
| `M-c` | Fuzzy `cd` into a subdirectory (fzf) |
| `$EDITOR` | `nvim` if installed, else `vim`; always `vim` over SSH |
| tmux auto-attach | A new interactive shell attaches to tmux, or starts it |
| `ssh` | Wrapper: turns tmux `focus-events` off while connected, then back on |
| `aws sso login` | Same wrapper; every other `aws` subcommand passes straight through |
| kubectl / helm | Shell completion, loaded only when the tool is installed |
| pyenv | Loaded only when installed |
| `GPG_TTY` | Set, so `gpg` can prompt for a passphrase in the terminal |

PATH additions: Homebrew's `bin` and `~/.gnubin` (GNU tools shadow the BSD ones
on macOS), the Google Cloud SDK `bin` dirs, and `~/go/bin`.

`~/.zshrc.local` is sourced last, for machine-local settings that should not
be tracked.

## Git aliases (Oh My Zsh `git` plugin)

The plugin defines a few hundred aliases; these are the common ones, checked
against the live shell. Run `alias | grep git` for the rest.

| Alias | Runs |
|-------|------|
| `g` | `git` |
| `gst` / `gss` | `git status` / `git status --short` |
| `ga` / `gaa` | `git add` / `git add --all` |
| `gc` | `git commit --verbose` |
| `gcmsg` | `git commit --message` |
| `gd` / `gds` | `git diff` / `git diff --staged` |
| `gsw` / `gswc` | `git switch` / `git switch --create` |
| `gco` / `gcb` | `git checkout` / `git checkout -b` |
| `gb` | `git branch` |
| `gf` | `git fetch` |
| `gl` | `git pull` |
| `gp` | `git push` |
| `gpf` | `git push --force-with-lease --force-if-includes` |
| `glo` / `glog` | `git log --oneline --decorate` (`glog` adds `--graph`) |
| `grb` / `grbi` | `git rebase` / `git rebase --interactive` |
| `gsta` / `gstp` | `git stash push` / `git stash pop` |
| `grs` / `grst` | `git restore` / `git restore --staged` |

## Python virtualenvs (uv-virtualenvwrapper)

Virtualenvs live in `~/.venvs` (`$WORKON_HOME`). The `python` section creates
`~/.venvs/base`, pinned to Python 3.14, with a general scripting package set.

| Command | Action |
|---------|--------|
| `workon` | List virtualenvs |
| `workon <name>` | Activate one |
| `mkvirtualenv <name>` | Create and activate one |
| `rmvirtualenv <name>` | Delete one |
| `lsvirtualenv` | List virtualenvs |
| `deactivate` | Leave the active virtualenv (only defined while one is active) |

## Monitor and cloud aliases

The monitor aliases (`mon-mac`, `mon-linux` and friends) are in
[monitors](monitors.md). Cloud and Docker commands are in
[cloud tools](cloud-tools.md) and [Docker](docker.md).
