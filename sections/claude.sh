# shellcheck shell=bash
# Section: claude
# shellcheck disable=SC2088,SC2015

# -- 14. Claude Code -----------------------------------------------------------

CLAUDE_SETTINGS_FILE="$HOME/.claude/settings.json"
CLAUDE_HOOKS_DIR="$HOME/.claude/hooks"
# Commands as written into settings.json; Claude Code runs them through a
# shell, so $HOME expands there. They double as the idempotency keys.
# shellcheck disable=SC2016  # $HOME must stay literal until the hook runs
CLAUDE_ORIENT_HOOK='python3 "$HOME/.claude/hooks/orient.py"'
# shellcheck disable=SC2016  # same: expanded by Claude Code's shell
CLAUDE_GUARD_HOOK='node "$HOME/.claude/hooks/claude-injection-guard.mjs"'
CLAUDE_HOOK_TIMEOUT_SECONDS=10

# Append one hook group to an event in settings.json unless a hook with the
# same command is already registered there. Leaves every other key alone and
# replaces the file atomically. Args: event, matcher ("" for none), command.
_add_claude_hook() {
    local event="$1" matcher="$2" command="$3" tmp_file
    if [[ -f "$CLAUDE_SETTINGS_FILE" ]] && jq -e --arg event "$event" --arg cmd "$command" \
        '[.hooks[$event][]?.hooks[]?.command] | index($cmd) != null' \
        "$CLAUDE_SETTINGS_FILE" >/dev/null 2>&1; then
        ok "Claude Code ${event} hook already registered: ${command}"
        return 0
    fi
    if [[ "$DRY_RUN" == "true" ]]; then
        printf '\e[2;37m  [dry] register %s hook in %s: %s\e[0m\n' \
            "$event" "$CLAUDE_SETTINGS_FILE" "$command"
        return 0
    fi
    command_exists jq || { warn "jq not found; cannot edit ${CLAUDE_SETTINGS_FILE}"; return 1; }
    [[ -f "$CLAUDE_SETTINGS_FILE" ]] || printf '{}\n' > "$CLAUDE_SETTINGS_FILE" || return 1
    # Beside the target so the mv is an atomic same-filesystem rename.
    tmp_file="$(mktemp "${CLAUDE_SETTINGS_FILE}.XXXXXX")" || return 1
    if ! jq --arg event "$event" --arg matcher "$matcher" --arg cmd "$command" \
        --argjson timeout "$CLAUDE_HOOK_TIMEOUT_SECONDS" '
        ({hooks: [{type: "command", command: $cmd, timeout: $timeout}]}
            + (if $matcher == "" then {} else {matcher: $matcher} end)) as $group
        | .hooks[$event] = ((.hooks[$event] // []) + [$group])' \
        "$CLAUDE_SETTINGS_FILE" > "$tmp_file"; then
        rm -f "$tmp_file"
        warn "${CLAUDE_SETTINGS_FILE} is not valid JSON; leaving it untouched"
        return 1
    fi
    mv "$tmp_file" "$CLAUDE_SETTINGS_FILE" || return 1
    ok "Registered Claude Code ${event} hook: ${command}"
}

# The orient hook and the prompt-injection guard, shared with Copilot CLI.
# set -e does not apply inside a function called from an || list, so each
# step is checked explicitly.
_install_claude_hooks() {
    run mkdir -p "$CLAUDE_HOOKS_DIR" || return 1
    _link_tool "${SCRIPT_DIR}/configs/hooks/orient.py" "${CLAUDE_HOOKS_DIR}/orient.py" \
        && _add_claude_hook SessionStart "startup|resume" "$CLAUDE_ORIENT_HOOK" \
        || warn "orient hook not installed (continuing)"

    if ! command_exists node; then
        warn "node not found; skipping the prompt-injection guard hook"
        return 0
    fi
    _link_tool "${SCRIPT_DIR}/configs/hooks/claude-injection-guard.mjs" \
        "${CLAUDE_HOOKS_DIR}/claude-injection-guard.mjs" || return 1
    _add_claude_hook SessionStart "" "$CLAUDE_GUARD_HOOK" || return 1
    _add_claude_hook PreToolUse "Bash" "$CLAUDE_GUARD_HOOK" || return 1
    _add_claude_hook PostToolUse "Bash|WebFetch" "$CLAUDE_GUARD_HOOK"
}

section_claude() {
    log "Setting up Claude Code..."

    if command_exists claude; then
        ok "Claude Code already installed."
    else
        case "$OS" in
            macos|linux|wsl)
                if [[ "$DRY_RUN" == "true" ]]; then
                    printf '\e[2;37m  [dry] install Claude Code via fetch_and_run\e[0m\n'
                else
                    fetch_and_run "https://claude.ai/install.sh"
                fi
                ;;
            *)
                warn "Unsupported OS. Install manually: https://docs.anthropic.com/en/docs/claude-code/getting-started"
                return 1
                ;;
        esac
    fi

    local claude_dir="$HOME/.claude"
    local claude_global="${claude_dir}/CLAUDE.md"
    local claude_src="${SCRIPT_DIR}/configs/claude-instructions.md"
    install_instructions "$claude_dir" "$claude_global" "$claude_src" "Claude Code"

    # Install local skills from this repo
    local skills_dir="${claude_dir}/skills"
    _install_local_skills "$skills_dir"
    ok "All local skills installed to ~/.claude/skills/"

    _install_claude_hooks || warn "Claude Code hooks incomplete (continuing)"

    # gstack — virtual engineering team for Claude Code
    local gstack_dir="$HOME/.claude/skills/gstack"
    install_gstack "$gstack_dir" "--quiet"

    ok "Claude Code configured."
    log "To authenticate, run: claude"
    log "To install Superpowers, run inside a Claude Code session:"
    printf '    /plugin install superpowers@claude-plugins-official --global\n'
}

# -- 15. OpenAI Codex CLI (ChatGPT CLI) ---------------------------------------

# -- Verification (--verify mode) ---------------------------------------------
# shellcheck disable=SC2088  # Tilde in quoted strings is intentional display text
# shellcheck disable=SC2015  # A && B || C pattern is safe here (pass/fail always succeed)

verify_claude() {
    command_exists claude               && pass "Claude Code installed"                         || fail "Claude Code not installed"
    if command_exists claude; then
        claude --version &>/dev/null    && pass "claude --version works"                       || fail "claude --version failed"
    fi
    [[ -f "$HOME/.claude/CLAUDE.md" ]]  && pass "Claude Code instructions written"             || fail "Claude Code instructions missing"
    local hook_event hook_command hook_script
    for hook_event in "SessionStart:$CLAUDE_ORIENT_HOOK" "SessionStart:$CLAUDE_GUARD_HOOK" \
        "PreToolUse:$CLAUDE_GUARD_HOOK" "PostToolUse:$CLAUDE_GUARD_HOOK"; do
        hook_command="${hook_event#*:}"
        hook_event="${hook_event%%:*}"
        hook_script="${hook_command##*/}"
        hook_script="${hook_script%\"}"
        jq -e --arg event "$hook_event" --arg cmd "$hook_command" \
            '[.hooks[$event][]?.hooks[]?.command] | index($cmd) != null' \
            "$CLAUDE_SETTINGS_FILE" >/dev/null 2>&1 \
            && pass "${hook_event} hook registered: ${hook_script}" \
            || fail "${hook_event} hook not registered: ${hook_script}"
    done
    [[ -L "$CLAUDE_HOOKS_DIR/orient.py" && -L "$CLAUDE_HOOKS_DIR/claude-injection-guard.mjs" ]] \
        && pass "hook scripts linked into ~/.claude/hooks" \
        || fail "hook scripts not linked into ~/.claude/hooks"
    { command_exists bun || [[ -x "$HOME/.bun/bin/bun" ]]; } \
                                        && pass "bun installed (gstack dependency)"            || fail "bun not installed (required by gstack)"
    [[ -d "$HOME/.claude/skills/gstack" ]] \
                                        && pass "gstack installed"                             || fail "gstack not installed"

    # Check local skills installed
    local skill src skills_dir="$HOME/.claude/skills"
    [[ -d "$skills_dir" ]] \
        && pass "Claude skills directory exists" \
        || fail "Claude skills directory missing (~/.claude/skills/)"
    for src in "${SCRIPT_DIR}/skills"/*/; do
        [[ -d "$src" ]] || continue
        skill="$(basename "$src")"
        [[ -f "${skills_dir}/${skill}/SKILL.md" ]] \
            && pass "Claude skill installed: ${skill}" \
            || fail "Claude skill missing: ${skill}"
    done

    # Cross-tool parity check. Only meaningful when both tools have a skills
    # directory; find on a missing one exits non-zero, which under pipefail
    # would abort the whole verify run on a Claude-only machine.
    local copilot_skills_dir="$HOME/.copilot/skills" copilot_count claude_count
    if [[ -d "$copilot_skills_dir" && -d "$skills_dir" ]]; then
        copilot_count=$(find "$copilot_skills_dir" -maxdepth 2 -name "SKILL.md" 2>/dev/null | wc -l | tr -d ' ')
        claude_count=$(find "$skills_dir" -maxdepth 2 -name "SKILL.md" 2>/dev/null | wc -l | tr -d ' ')
        if [[ "$copilot_count" -gt 0 && "$claude_count" -gt 0 ]]; then
            if [[ "$copilot_count" -eq "$claude_count" ]]; then
                pass "Skills parity: ${copilot_count} skills in both tools"
            else
                warn "Skills drift: Copilot has ${copilot_count}, Claude has ${claude_count}"
            fi
        fi
    fi
}
