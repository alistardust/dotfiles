# Docker

Opt-in: `./setup.sh --docker` (or `--only docker`, or `--all`).

| Platform | Setup |
|----------|-------|
| macOS | Colima runs the engine in a VM, started at login via `brew services`. The Homebrew `docker` CLI plus the compose and buildx plugins, registered in `~/.docker/config.json`. No Docker Desktop. |
| Linux | Docker Engine from Docker's official repo (pacman on Arch), the service enabled under systemd, and you added to the `docker` group. Log out and back in once before using docker without `sudo`. |

## Colima (macOS)

| Command | Action |
|---------|--------|
| `colima status` | Is the VM running? |
| `colima start` / `colima stop` | Start / stop the VM |
| `colima list` | List instances with their CPU, memory and disk |
| `colima delete` | Delete the VM and everything in it |
| `brew services list` | Check that the `colima` login service is `started` |

## Checks

| Command | Action |
|---------|--------|
| `docker run --rm hello-world` | End-to-end test |
| `docker info` | Engine details; fails if the engine is not running |
| `docker compose version` / `docker buildx version` | Plugins are found |
| `./setup.sh --verify --only docker` | All of the above at once |

The `docker` group on Linux is root-equivalent: anyone in it can get root on
the machine through the daemon. That was a deliberate choice for convenience.
