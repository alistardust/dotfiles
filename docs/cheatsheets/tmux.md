# tmux

Base config is [gpakosz/.tmux](https://github.com/gpakosz/.tmux); the
`tmux` section adds a few bindings to `~/.tmux.conf.local`. Every key below
was read from tmux's key table (`tmux list-keys`) with this config loaded.

The prefix is **`C-a`**. `C-b` is unbound so it passes through to a nested or
remote tmux. Press `C-a C-a` to send a literal `C-a` to the program inside.
Mouse mode is on.

Keys below are pressed after the prefix unless marked "no prefix".

## Windows

| Key | Action |
|-----|--------|
| `c` | New window |
| `a` / `Tab` | Last (previously used) window |
| `n` / `C-l` | Next window |
| `C-h` | Previous window |
| `1` to `9` | Go to window 1 to 9 (`0` goes to window 10) |
| `'` | Prompt for a window number |
| `,` | Rename window |
| `.` | Move window to another index |
| `C-S-H` / `C-S-L` | Move window left / right |
| `&` | Kill window (asks first) |
| `f` | Find window by name |
| `w` | Pick a window from a tree |

## Panes

| Key | Action |
|-----|--------|
| `-` | Split, new pane below (opens in the current pane's directory) |
| `_` | Split, new pane to the right (same) |
| `h` `j` `k` `l` | Move to the pane left / down / up / right |
| `H` `J` `K` `L` | Resize pane by 2 cells (repeatable) |
| `z` | Zoom pane to full window and back |
| `+` | Maximize pane into its own window and back |
| `;` | Last pane |
| `o` | Next pane |
| `<` / `>` | Swap pane up / down |
| `!` | Break pane out into a new window |
| `x` | Kill pane (asks first) |
| `q` | Show pane numbers |
| `T` | Set pane title |
| `Space` | Cycle layouts |
| `M-1` to `M-5` | Even horizontal, even vertical, main horizontal, main vertical, tiled |

## Sessions

| Key | Action |
|-----|--------|
| `C-c` | New session |
| `$` | Rename session |
| `s` | Pick a session from a tree |
| `C-f` | Find session by name |
| `S-Tab` | Last session |
| `(` / `)` | Previous / next session |
| `d` | Detach |

New interactive shells attach to a running session automatically (or start
one), unless you are already inside tmux or running under CI.

## Copy mode (vi keys)

| Key | Action |
|-----|--------|
| prefix `[` or prefix `Enter` | Enter copy mode |
| `v` | Start selection |
| `V` | Select whole lines |
| `C-v` | Toggle rectangle selection |
| `y` or `Enter` | Copy selection to the system clipboard and a tmux buffer, then exit |
| `/` / `?` | Search down / up |
| `n` / `N` | Next / previous match |
| `H` / `L` | Start / end of line |
| `q` or `Escape` | Exit copy mode |
| prefix `]` or prefix `p` | Paste |
| prefix `y` | Copy the most recent tmux buffer to the clipboard |
| prefix `b` | List paste buffers |

Scrolling up with the mouse wheel also enters copy mode, and dragging with the
mouse selects and copies.

Copies reach the system clipboard because setup turns on
`tmux_conf_copy_to_os_clipboard`: `pbcopy` on macOS, `xsel`, `xclip` or
`wl-copy` on Linux. Prefix `y` copies the most recent tmux buffer again.

## Config and misc

| Key | Action |
|-----|--------|
| `r` | Reload config |
| `e` | Edit `~/.tmux.conf.local` in a new window |
| `m` | Toggle mouse mode |
| `F` | Toggle `focus-events` (dotfiles addition) |
| `?` | List every key binding |
| `/` | Describe one key |
| `:` | Command prompt |
| `t` | Clock |
| `C-l` (no prefix) | Clear the screen and the scrollback history |

`F` exists because terminal focus escape sequences can leak into the pane as
garbage when a browser opens for SSO. The `ssh` and `aws sso login` shell
wrappers already turn `focus-events` off for you while they run (see
[zsh](zsh.md)).

## Automatic window names

`scripts/tmux-rename.zsh` is installed as a zsh hook. On every prompt and
`cd` it names the window after the git repo, adding a ticket ID such as
`OPS-1234` when the branch name contains one. It only renames windows that
have a single pane, and it sets each pane's title as well.

To stop it renaming the current window, set a manual override:

```bash
tmux set-environment -g "@manual_name_$(tmux display-message -p '#{window_id}')" 1
```
