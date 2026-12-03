# Linux desktop (KDE Plasma)

## Mac-style shortcuts (keyd)

The `keyd` section (Linux bare metal only) installs keyd with
`configs/keyd.conf`, which maps Meta (the Super / Windows key, in the Cmd
position) to the Ctrl shortcuts below, system-wide:

| Shortcut | Becomes | Action |
|----------|---------|--------|
| `Meta+C` | `Ctrl+C` | Copy |
| `Meta+V` | `Ctrl+V` | Paste |
| `Meta+X` | `Ctrl+X` | Cut |
| `Meta+Z` | `Ctrl+Z` | Undo |
| `Meta+A` | `Ctrl+A` | Select all |

Every other Meta combination (Meta alone, Meta+Space, Meta+Tab, Meta+D and so
on) passes through, so KDE's own shortcuts keep working. Log out and back in
after the first install.

## Virtual desktops

Taken from the README's KDE notes, not checked against a live KDE session.
[MACsimize6](https://github.com/Ubiquitine/MACsimize6), a KWin script, moves a
fullscreened or maximized window onto its own desktop, like macOS Spaces, and
removes it again when the window is restored. Setup does not install it; add
it by hand.

| Shortcut | Action |
|----------|--------|
| `Meta+Ctrl+Left` / `Right` | Adjacent desktop |
| `Ctrl+F1` to `Ctrl+F4` | Desktop 1 to 4 |
| `Meta+W` | Overview of all windows and desktops |
| `Meta+F9` / `Ctrl+F9` | Windows on this desktop |
| `Meta+F10` / `Ctrl+F10` | Windows on all desktops |
