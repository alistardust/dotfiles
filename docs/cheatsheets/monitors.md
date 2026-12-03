# Monitors

The `ddcutil` section writes these to `~/.zshrc` (between
`# >>> ddcutil aliases <<<` markers): `ddcutil` on Linux, `m1ddc` on macOS.
They switch the two shared external monitors between machines over DDC/CI.
The full hardware notes and the one-time macOS setup are in
[monitor-setup.md](../monitor-setup.md).

| Command | Action |
|---------|--------|
| `mon-mac` | Both monitors to the MacBook |
| `mon-linux` | Both monitors to the Linux box (on Linux it also restores the KDE layout) |
| `mon-status` | Show what each monitor is set to (macOS: the displays m1ddc sees) |
| `main-dp` / `main-hdmi` | Main monitor to DisplayPort (Linux) / HDMI (Mac) |
| `top-dp` / `top-usbc` | Top monitor to DisplayPort (Linux) / USB-C (Mac) |
| `top-bright` | Show the top monitor's brightness |
| `top-set-bright <0-100>` | Set it |
| `mon-discover` | macOS only: list display numbers, for first-time setup |

On macOS the display numbers default to main `2` and top `3`. If `mon-discover`
shows different ones, export `MON_MAIN_NUM` and `MON_TOP_NUM`. Export
`MON_MAC_LAYOUT` as the output of `displayplacer list` and `mon-mac` will also
restore your display arrangement.

Put those exports in `~/.zshenv`. The setup comments and `monitor-setup.md`
say `~/.zshrc.local`, but nothing sources that file yet, so values set there
have no effect.
