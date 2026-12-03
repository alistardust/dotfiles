# Vim (short version)

The vim config is its own repo, [alistardust/.vim](https://github.com/alistardust/.vim)
(`Divine` branch), cloned to `~/.vim` by the `vim` section. This is the short
version. The full guide is `~/.vim/CHEATSHEET.md`, and the complete mapping
tables are in `~/.vim/README.md`.

Leader is `,`. Mappings below were checked against the loaded config.

## Everyday

| Key | Action |
|-----|--------|
| `jk` or `jj` (insert) | Exit insert mode |
| `,w` / `,W` | Save / save all |
| `,q` | Quit |
| `U` | Redo |
| `Y` | Yank to end of line |
| `,y` / `,p` | Yank to / paste from the system clipboard |
| `-` / `_` | Move the current line down / up |
| `Enter` | Insert a blank line below |
| `,<Space>` | Clear search highlights |
| `,;` | Start a `:%s` substitute for the word under the cursor |
| `,s` | Strip trailing whitespace |
| `,n` | Cycle line numbers: relative, absolute, off |
| `Space` | Open or close the fold under the cursor |
| `,ev` | Edit `.vimrc` in a split |

## Windows and files

| Key | Action |
|-----|--------|
| `C-h` `C-j` `C-k` `C-l` | Move between splits |
| `,-` / `,_` | Split horizontally / vertically |
| `,+` | Zoom the current window and back |
| `,<Tab>` | Switch between the last two files |
| `,b` | Buffer list (Buffergator) |
| `C-p` | Fuzzy file finder (`:Files`); only mapped when `fzf` is installed |
| `C-b` | Symbol outline (Tagbar) |
| `C-u` | Undo tree |

## Git (fugitive)

| Key | Action |
|-----|--------|
| `,gs` | Status window: `-` stages or unstages, `=` shows the diff |
| `,gd` | Diff the file against the index |
| `,gb` | Blame |
| `,gl` | Log |
| `,gv` / `,gV` | Commit graph / history of this file |
| `]c` / `[c` | Next / previous changed hunk |

## NERDTree

| Key | Action |
|-----|--------|
| `C-n` | Open or close the tree |
| `C-f` | Reveal the current file in the tree |
| `s` / `i` / `t` | Open in vertical split / horizontal split / new tab |
| `I` | Show or hide hidden files |
| `?` | NERDTree help |

File operations are in the `m` menu. Put the cursor on a node, press `m`,
then:

| Key | Action |
|-----|--------|
| `a` | Add a file under that directory; end the name with `/` for a directory |
| `c` | Copy the node; edit the pre-filled path to the destination |
| `m` | Move or rename |
| `d` | Delete |
| `p` | Copy the node's path to the clipboard |
| `r` | Reveal in Finder (macOS) |

The add and copy prompts start with the current path filled in, and `Tab`
completes paths. Copy asks before overwriting.

## Deleting JSON blocks

Start these from column 1 (press `0` first). If the cursor is on a `"`,
Vim's bracket matching can stop at the wrong brace.

| Keys | Deletes |
|------|---------|
| `0V$%d` on a `"key": {` line | The key and its whole value |
| `da{` / `da[` | The enclosing object / array, brackets included |
| `di{` | Everything inside the enclosing object, keeping the braces |
| `0V]}kd` | From this line to the end of the enclosing object, keeping the `}` |
| `0mx`, then `va[<Esc>`, then `:'x,'>-1d` | From this line to the end of the enclosing array, keeping the `]` |
| `d/^  "/` | Up to the next top-level key (2-space indent) |
| `Space` then `dd` | A whole object or array, after folding it shut |

After deleting the last item of an object or array, the item above keeps a
trailing comma, which is invalid JSON: go there and press `$x`. Check the file
with `:%!jq .`, which reformats valid JSON and shows the error otherwise.
`zM` closes every fold and `zR` opens them again.
