# shellcheck shell=bash
# Section: docker (opt-in; use --docker or --all)
# shellcheck disable=SC2015

# -- Docker ---------------------------------------------------------------------
# macOS: Colima runs the Docker engine in a VM, with the docker CLI and the
# compose and buildx plugins from Homebrew. No Docker Desktop licence needed.
# Linux: Docker Engine from Docker's own repos (distro builds lag), with the
# daemon enabled under systemd and the user added to the docker group.
#
# Helpers return non-zero on failure and section_docker turns that into a
# warning. set -e does not apply inside a function called from an || list,
# so each helper checks its own commands explicitly.

DOCKER_BREW_PACKAGES=(colima docker docker-compose docker-buildx)
DOCKER_ENGINE_PACKAGES=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)
DOCKER_ARCH_PACKAGES=(docker docker-compose docker-buildx)
DOCKER_DOWNLOAD_BASE="https://download.docker.com/linux"
DOCKER_APT_KEYRING="/etc/apt/keyrings/docker.asc"
DOCKER_APT_SOURCES="/etc/apt/sources.list.d/docker.sources"
DOCKER_YUM_REPO="/etc/yum.repos.d/docker-ce.repo"
DOCKER_CONFIG_FILE="$HOME/.docker/config.json"
# Colima boots a VM on first start; give it time before declaring failure.
DOCKER_READY_TIMEOUT_SECONDS=180
DOCKER_READY_POLL_SECONDS=5

_docker_os_release_field() {
    local field="$1"
    [[ -r /etc/os-release ]] || return 1
    # shellcheck source=/dev/null
    (. /etc/os-release && printf '%s\n' "${!field:-}")
}

# -- macOS ----------------------------------------------------------------------

_install_docker_brew_packages() {
    local pkg
    for pkg in "${DOCKER_BREW_PACKAGES[@]}"; do
        if brew list --formula "$pkg" &>/dev/null; then
            ok "Already installed: $pkg"
        else
            run brew install "$pkg" < /dev/null || return 1
        fi
    done
}

# Homebrew's compose and buildx are CLI plugins; docker only finds them when
# their directory is in cliPluginsExtraDirs. Merge the key, keep the rest.
_add_docker_plugin_dir() {
    local plugin_dir tmp_file
    plugin_dir="$(brew --prefix)/lib/docker/cli-plugins" || return 1
    if [[ -f "$DOCKER_CONFIG_FILE" ]] && jq -e --arg dir "$plugin_dir" \
        '(.cliPluginsExtraDirs // []) | index($dir) != null' \
        "$DOCKER_CONFIG_FILE" >/dev/null 2>&1; then
        ok "docker CLI plugin dir already configured"
        return 0
    fi
    if [[ "$DRY_RUN" == "true" ]]; then
        printf '\e[2;37m  [dry] add %s to cliPluginsExtraDirs in %s\e[0m\n' \
            "$plugin_dir" "$DOCKER_CONFIG_FILE"
        return 0
    fi
    command_exists jq || { warn "jq not found; cannot edit ${DOCKER_CONFIG_FILE}"; return 1; }
    mkdir -p "$(dirname "$DOCKER_CONFIG_FILE")" || return 1
    [[ -f "$DOCKER_CONFIG_FILE" ]] || printf '{}\n' > "$DOCKER_CONFIG_FILE" || return 1
    # Write beside the target so the mv is an atomic same-filesystem rename.
    tmp_file="$(mktemp "${DOCKER_CONFIG_FILE}.XXXXXX")" || return 1
    if ! jq --arg dir "$plugin_dir" \
        '.cliPluginsExtraDirs = ((.cliPluginsExtraDirs // []) + [$dir])' \
        "$DOCKER_CONFIG_FILE" > "$tmp_file"; then
        rm -f "$tmp_file"
        warn "${DOCKER_CONFIG_FILE} is not valid JSON; leaving it untouched"
        return 1
    fi
    mv "$tmp_file" "$DOCKER_CONFIG_FILE" || return 1
    ok "Added ${plugin_dir} to cliPluginsExtraDirs"
}

_colima_service_running() {
    [[ "$(brew services info colima --json 2>/dev/null | jq -r '.[0].running')" == "true" ]]
}

_start_colima_service() {
    if _colima_service_running; then
        ok "colima service already running"
        return 0
    fi
    run brew services start colima
}

# Poll until the engine answers, so the section ends with docker usable.
_wait_for_docker() {
    local waited=0
    [[ "$DRY_RUN" == "true" ]] && return 0
    until docker info &>/dev/null; do
        if (( waited >= DOCKER_READY_TIMEOUT_SECONDS )); then
            warn "docker not ready after ${DOCKER_READY_TIMEOUT_SECONDS}s; check: colima status"
            return 1
        fi
        sleep "$DOCKER_READY_POLL_SECONDS"
        waited=$(( waited + DOCKER_READY_POLL_SECONDS ))
    done
    ok "docker engine is reachable"
}

_install_docker_macos() {
    _install_docker_brew_packages || return 1
    _add_docker_plugin_dir || return 1
    _start_colima_service || return 1
    _wait_for_docker
}

# -- Linux ----------------------------------------------------------------------

# Print "<repo-path> <apt-suite>" for Debian-family systems. Ubuntu and its
# derivatives use the ubuntu repo and UBUNTU_CODENAME; others use debian.
_docker_apt_target() {
    local id id_like codename
    id="$(_docker_os_release_field ID)" || return 1
    id_like="$(_docker_os_release_field ID_LIKE)"
    if [[ "$id" == "ubuntu" || " $id_like " == *" ubuntu "* ]]; then
        codename="$(_docker_os_release_field UBUNTU_CODENAME)"
        [[ -n "$codename" ]] || codename="$(_docker_os_release_field VERSION_CODENAME)"
        printf 'ubuntu %s\n' "$codename"
    else
        printf 'debian %s\n' "$(_docker_os_release_field VERSION_CODENAME)"
    fi
}

_add_docker_apt_repo() {
    local repo suite arch
    if [[ -f "$DOCKER_APT_SOURCES" ]]; then
        ok "Docker apt repository already configured"
        return 0
    fi
    read -r repo suite < <(_docker_apt_target) || return 1
    [[ -n "$suite" ]] || { warn "cannot read the release codename from /etc/os-release"; return 1; }
    log "Adding Docker apt repository (${repo} ${suite})..."
    if [[ "$DRY_RUN" == "true" ]]; then
        printf '\e[2;37m  [dry] write %s and %s\e[0m\n' "$DOCKER_APT_KEYRING" "$DOCKER_APT_SOURCES"
        return 0
    fi
    arch="$(dpkg --print-architecture)" || return 1
    sudo install -m 0755 -d /etc/apt/keyrings || return 1
    sudo curl -fsSL "${DOCKER_DOWNLOAD_BASE}/${repo}/gpg" -o "$DOCKER_APT_KEYRING" || return 1
    sudo chmod a+r "$DOCKER_APT_KEYRING" || return 1
    # The sources file is the idempotency guard, so write it only after the key.
    printf 'Types: deb\nURIs: %s/%s\nSuites: %s\nComponents: stable\nArchitectures: %s\nSigned-By: %s\n' \
        "$DOCKER_DOWNLOAD_BASE" "$repo" "$suite" "$arch" "$DOCKER_APT_KEYRING" \
        | sudo tee "$DOCKER_APT_SOURCES" >/dev/null
}

# Docker documents fedora, rhel and centos repos. Rocky and Alma are RHEL
# rebuilds that Docker does not document; the rhel repo is the closest match.
_docker_yum_repo_path() {
    local id
    id="$(_docker_os_release_field ID)" || return 1
    case "$id" in
        fedora)                 echo "fedora" ;;
        centos)                 echo "centos" ;;
        rhel|rocky|almalinux)   echo "rhel" ;;
        *) warn "no Docker repo mapping for distro '${id}'"; return 1 ;;
    esac
}

_add_docker_yum_repo() {
    local repo_path repo_file
    if [[ -f "$DOCKER_YUM_REPO" ]]; then
        ok "Docker yum repository already configured"
        return 0
    fi
    repo_path="$(_docker_yum_repo_path)" || return 1
    log "Adding Docker yum repository (${repo_path})..."
    if [[ "$DRY_RUN" == "true" ]]; then
        printf '\e[2;37m  [dry] write %s\e[0m\n' "$DOCKER_YUM_REPO"
        return 0
    fi
    # Same file "dnf config-manager" would fetch, without its dnf4/dnf5 split.
    repo_file="$(mktemp)" || return 1
    register_cleanup "$repo_file"
    curl -fsSL -o "$repo_file" "${DOCKER_DOWNLOAD_BASE}/${repo_path}/docker-ce.repo" || return 1
    sudo install -m 644 "$repo_file" "$DOCKER_YUM_REPO"
}

_install_docker_engine() {
    local mgr
    case "$(detect_linux_distro)" in
        debian)
            _add_docker_apt_repo || return 1
            run sudo apt-get update -y || return 1
            run sudo apt-get install -y "${DOCKER_ENGINE_PACKAGES[@]}" ;;
        rhel*)
            command_exists dnf && mgr="dnf" || mgr="yum"
            _add_docker_yum_repo || return 1
            run sudo "$mgr" install -y "${DOCKER_ENGINE_PACKAGES[@]}" ;;
        arch)
            run sudo pacman -S --needed --noconfirm "${DOCKER_ARCH_PACKAGES[@]}" ;;
        *)
            warn "Unsupported distro  - skipping Docker"
            return 1 ;;
    esac
}

_enable_docker_service() {
    if [[ ! -d /run/systemd/system ]]; then
        warn "systemd is not running; start dockerd yourself (on WSL, enable systemd in /etc/wsl.conf)"
        return 1
    fi
    if systemctl is-enabled --quiet docker 2>/dev/null \
        && systemctl is-active --quiet docker 2>/dev/null; then
        ok "docker service already enabled and running"
        return 0
    fi
    run sudo systemctl enable --now docker
}

# Membership in the docker group is root-equivalent; chosen deliberately so
# docker works without sudo. Takes effect at the next login.
_add_user_to_docker_group() {
    if id -nG "$USER" 2>/dev/null | tr ' ' '\n' | grep -qx docker; then
        ok "${USER} already in the docker group"
        return 0
    fi
    run sudo usermod -aG docker "$USER" || return 1
    [[ "$DRY_RUN" == "true" ]] \
        || warn "Added ${USER} to the docker group; log out and back in to use docker without sudo"
}

_install_docker_linux() {
    _install_docker_engine || return 1
    _enable_docker_service || warn "docker service not enabled (continuing)"
    _add_user_to_docker_group
}

section_docker() {
    log "Setting up Docker..."
    case "$OS" in
        macos)     _install_docker_macos || warn "Docker setup incomplete (continuing)" ;;
        linux|wsl) _install_docker_linux || warn "Docker setup incomplete (continuing)" ;;
        *)         warn "Unsupported OS  - skipping Docker" ;;
    esac
}

# -- Verification (--verify mode) -------------------------------------------------

verify_docker() {
    command_exists docker && pass "docker CLI installed" || { fail "docker CLI not installed"; return; }
    docker compose version &>/dev/null && pass "docker compose plugin works" || fail "docker compose plugin not found"
    docker buildx version &>/dev/null && pass "docker buildx plugin works"   || fail "docker buildx plugin not found"
    case "$OS" in
        macos)
            _colima_service_running && pass "colima service running" || fail "colima service not running" ;;
        linux|wsl)
            systemctl is-active --quiet docker 2>/dev/null \
                && pass "docker service active" || fail "docker service not active"
            id -nG "$USER" 2>/dev/null | tr ' ' '\n' | grep -qx docker \
                && pass "${USER} in docker group" || fail "${USER} not in docker group" ;;
    esac
    docker info &>/dev/null && pass "docker engine reachable" || fail "docker engine not reachable"
}
