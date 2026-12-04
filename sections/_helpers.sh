# shellcheck shell=bash
# Shared helper functions sourced by setup.sh before other section modules.

ensure_bun() {
    local bun_bin="$HOME/.bun/bin/bun"
    if command_exists bun || [[ -x "$bun_bin" ]]; then
        ok "bun already installed: $(bun --version 2>/dev/null || "$bun_bin" --version)"
        return 0
    fi

    log "Installing Bun..."
    if [[ "$DRY_RUN" == "true" ]]; then
        printf '\e[2;37m  [dry] install Bun via fetch_and_run\e[0m\n'
        return 0
    fi

    fetch_and_run "https://bun.sh/install"

    command_exists bun || [[ -x "$bun_bin" ]] || { warn "bun not found after install"; return 1; }
    export PATH="$HOME/.bun/bin:$PATH"
}

# Markers that delimit the repo-managed region of an instructions file. Content
# between these lines is owned by this repo and re-synced on every run. Anything
# outside the markers (local overrides) is authored per-machine and never touched.
INSTRUCTIONS_MANAGED_BEGIN="# >>> dotfiles-managed (do not edit; setup.sh overwrites this block) <<<"
INSTRUCTIONS_MANAGED_END="# <<< dotfiles-managed >>>"

# Print the managed block (begin..end markers inclusive) from a file.
_managed_block() {
    local file="$1"
    awk -v b="$INSTRUCTIONS_MANAGED_BEGIN" -v e="$INSTRUCTIONS_MANAGED_END" \
        '$0==b{inblk=1} inblk{print} $0==e && inblk{exit}' "$file"
}

# True (0) when the seed's managed block differs from the dest's managed block.
_managed_block_differs() {
    local src_file="$1" dest_file="$2"
    [[ "$(_managed_block "$src_file")" != "$(_managed_block "$dest_file")" ]]
}

# True (0) when the file has exactly one BEGIN and one END marker with BEGIN
# strictly before END. Guards the splice against a hand-corrupted dest (missing,
# duplicated, or reversed markers) that would otherwise produce a garbled file.
_markers_well_formed() {
    local file="$1"
    awk -v b="$INSTRUCTIONS_MANAGED_BEGIN" -v e="$INSTRUCTIONS_MANAGED_END" '
        $0==b{nb++; if(bpos==0) bpos=NR}
        $0==e{ne++; if(epos==0) epos=NR}
        END{ exit !(nb==1 && ne==1 && bpos>0 && epos>bpos) }
    ' "$file"
}

# Print the path a symlink ultimately points at, following chains and resolving
# relative targets against each link's own directory. Hand-rolled rather than
# `readlink -f` because that flag is GNU-only; bare `readlink` is portable to
# BSD. The counter breaks symlink cycles instead of spinning forever.
_resolve_symlink() {
    local path="$1" target dir base count=0
    while [[ -L "$path" ]]; do
        if (( ++count > 40 )); then return 1; fi
        target="$(readlink "$path")" || return 1
        if [[ "$target" == /* ]]; then
            path="$target"
        else
            path="$(dirname "$path")/$target"
        fi
    done
    dir="$(cd -P "$(dirname "$path")" 2>/dev/null && pwd)" || return 1
    base="$(basename "$path")"
    printf '%s/%s' "$dir" "$base"
}

# Print the octal permission bits of a file, or nothing (return 1) if neither
# stat dialect yields a clean octal value. Tries GNU (-c %a) then BSD (-f %Lp);
# each result is validated as octal so a wrong-dialect stat that "succeeds" with
# garbage (e.g. GNU stat treating -f as --file-system) is rejected, not chmod'd.
_file_perms() {
    local file="$1" perms
    perms="$(stat -c '%a' "$file" 2>/dev/null)"
    if [[ "$perms" =~ ^[0-7]+$ ]]; then printf '%s' "$perms"; return 0; fi
    perms="$(stat -f '%Lp' "$file" 2>/dev/null)"
    if [[ "$perms" =~ ^[0-7]+$ ]]; then printf '%s' "$perms"; return 0; fi
    return 1
}

# Replace dest's managed block with the seed's managed block, preserving every
# line outside the markers (the local-overrides section). Splices via file
# concatenation so backslashes/code samples in the content are never mangled.
_sync_managed_block() {
    local src_file="$1" dest_file="$2"
    local head tail block out perms
    # A symlinked dest (e.g. the instructions file synced to cloud storage) must
    # be followed to its target first. The mv below is an atomic replace, which
    # would otherwise swap the symlink itself for a regular file and silently
    # detach the file from whatever the link pointed at.
    if [[ -L "$dest_file" ]]; then
        local resolved
        if ! resolved="$(_resolve_symlink "$dest_file")" || [[ ! -f "$resolved" ]]; then
            warn "${dest_file} is a symlink that does not resolve to a regular file; leaving it untouched."
            return 1
        fi
        dest_file="$resolved"
    fi
    # head/tail/block are scratch; out MUST live in dest's directory so the final
    # mv is a same-filesystem atomic rename (a cross-fs mv degrades to a
    # copy-then-unlink that can truncate dest and destroy local overrides).
    # The whole chain runs inside `if !` so a failure of the final mktemp (e.g.
    # dest dir not writable) is caught here rather than aborting under `set -e`.
    if ! { head="$(mktemp)" && tail="$(mktemp)" && block="$(mktemp)" \
        && out="$(mktemp "$(dirname "$dest_file")/.dotfiles-instr.XXXXXX")"; }; then
        warn "mktemp failed; leaving ${dest_file} untouched."
        rm -f "$head" "$tail" "$block" "$out" 2>/dev/null
        return 1
    fi
    # Read all three pieces; abort without writing if any read fails, so a
    # silent awk/IO error can never overwrite dest with an incomplete splice.
    if ! awk -v b="$INSTRUCTIONS_MANAGED_BEGIN" '$0==b{exit} {print}' "$dest_file" > "$head" \
        || ! awk -v e="$INSTRUCTIONS_MANAGED_END" 'found{print} $0==e{found=1}' "$dest_file" > "$tail" \
        || ! _managed_block "$src_file" > "$block"; then
        warn "failed to read managed block; leaving ${dest_file} untouched."
        rm -f "$head" "$tail" "$block" "$out"
        return 1
    fi
    if ! cat "$head" "$block" "$tail" > "$out"; then
        warn "failed to assemble managed block; leaving ${dest_file} untouched."
        rm -f "$head" "$tail" "$block" "$out"
        return 1
    fi
    # Preserve the destination's permissions across the atomic replace (mv from a
    # 0600 mktemp would otherwise reset them).
    if perms="$(_file_perms "$dest_file")"; then
        chmod "$perms" "$out" 2>/dev/null || true
    fi
    if ! mv "$out" "$dest_file"; then
        warn "failed to write managed block; leaving ${dest_file} untouched."
        rm -f "$head" "$tail" "$block" "$out"
        return 1
    fi
    rm -f "$head" "$tail" "$block"
}

# Install or update a tool's instructions file.
#
# If the seed carries the managed markers, the file is split into a repo-managed
# block (re-synced every run) and a local-overrides section (never touched):
#   - dest absent          -> write the seed verbatim (managed block + scaffold)
#   - dest has markers      -> re-sync only the managed block; keep local content
#   - dest lacks markers    -> warn and skip (never clobber a pre-split file)
#
# If the seed has no markers (legacy tools), the file is install-once: written
# only when absent, never overwritten.
install_instructions() {
    local dest_dir="$1"
    local dest_file="$2"
    local src_file="$3"
    local tool_name="$4"

    run mkdir -p "$dest_dir"

    if grep -qxF "$INSTRUCTIONS_MANAGED_BEGIN" "$src_file" 2>/dev/null \
        && grep -qxF "$INSTRUCTIONS_MANAGED_END" "$src_file" 2>/dev/null; then
        if [[ ! -f "$dest_file" ]]; then
            log "Writing ${tool_name} instructions (first-time bootstrap)..."
            if [[ "$DRY_RUN" == "true" ]]; then
                printf '\e[2;37m  [dry] copy %s to %s\e[0m\n' "$src_file" "$dest_file"
            else
                cp "$src_file" "$dest_file"
            fi
            ok "${tool_name} instructions written to ${dest_file}."
        elif _markers_well_formed "$dest_file"; then
            if _managed_block_differs "$src_file" "$dest_file"; then
                log "Re-syncing ${tool_name} managed block..."
                if [[ "$DRY_RUN" == "true" ]]; then
                    printf '\e[2;37m  [dry] re-sync managed block in %s (local overrides preserved)\e[0m\n' "$dest_file"
                    ok "${tool_name} managed block re-synced in ${dest_file}."
                elif _sync_managed_block "$src_file" "$dest_file"; then
                    ok "${tool_name} managed block re-synced in ${dest_file}."
                fi
            else
                ok "${tool_name} managed block up to date at ${dest_file}."
            fi
        elif grep -qxF "$INSTRUCTIONS_MANAGED_BEGIN" "$dest_file" 2>/dev/null \
            || grep -qxF "$INSTRUCTIONS_MANAGED_END" "$dest_file" 2>/dev/null; then
            warn "${tool_name} instructions at ${dest_file} have malformed managed markers (missing, duplicated, or reversed); leaving untouched. Fix the markers to a single ordered BEGIN/END pair to re-enable managed sync."
        else
            warn "${tool_name} instructions at ${dest_file} predate the managed/local split; leaving untouched. Add the marker blocks manually to enable managed sync."
        fi
    else
        if [[ -f "$dest_file" ]]; then
            ok "${tool_name} instructions already present at ${dest_file}; leaving local copy untouched."
        else
            log "Writing ${tool_name} instructions..."
            if [[ "$DRY_RUN" == "true" ]]; then
                printf '\e[2;37m  [dry] copy %s to %s\e[0m\n' "$src_file" "$dest_file"
            else
                cp "$src_file" "$dest_file"
            fi
            ok "${tool_name} instructions written to ${dest_file}."
        fi
    fi
}

_install_local_skills() {
    local target_dir="$1"
    local skill src dest
    run mkdir -p "$target_dir"
    for src in "${SCRIPT_DIR}/skills"/*/; do
        [[ -d "$src" ]] || continue
        skill="$(basename "$src")"
        dest="${target_dir}/${skill}"
        # Remove existing symlink (e.g., from superpowers/plugins) so repo version wins
        if [[ -L "$dest" ]]; then
           run rm "$dest"
        fi
        run mkdir -p "$dest"
        run cp -R "${src}/." "$dest/"
    done
}

install_gstack() {
    local gstack_dir="$1"
    local host_flag="$2"
    local clone_url="${3:-git@github.com:garrytan/gstack.git}"
    local clone_opts="${4:-}"

    if [[ -d "$gstack_dir" ]]; then
        ok "gstack already installed at ${gstack_dir}."
        return 0
    fi

    ensure_bun || return 1
    log "Installing gstack..."
    if [[ ! -d "$gstack_dir" ]]; then
        # shellcheck disable=SC2086  # clone_opts needs word splitting
        run git clone --single-branch --depth 1 $clone_opts "$(git_url "$clone_url")" "$gstack_dir"
    fi

    if [[ "$DRY_RUN" == "true" ]]; then
        printf '\e[2;37m  [dry] cd %s && ./setup %s\e[0m\n' "$gstack_dir" "$host_flag"
        ok "gstack installed (${host_flag})."
        return 0
    fi

    if [[ -d "$gstack_dir" ]]; then
        bash -c "cd '$gstack_dir' && ./setup $host_flag"
        ok "gstack installed (${host_flag})."
    fi
}

# Symlink target to link, idempotently. An optional third argument "sudo"
# creates the link as root, for system bin dirs.
_link_tool() {
    local target="$1" link="$2" as_root="${3:-}"
    local -a ln_cmd=(ln -s)
    [[ "$as_root" == "sudo" ]] && ln_cmd=(sudo ln -s)
    if [[ "$(readlink "$link" 2>/dev/null)" == "$target" ]]; then
        ok "${link} already links to ${target}"
    elif [[ -e "$link" || -L "$link" ]]; then
        warn "${link} exists and does not link to ${target}; leaving it." \
            "Remove it and re-run to relink."
        return 1
    elif [[ "$DRY_RUN" != "true" && ! -x "$target" ]]; then
        warn "${target} not found; cannot link ${link}"
        return 1
    else
        run "${ln_cmd[@]}" "$target" "$link"
    fi
}
