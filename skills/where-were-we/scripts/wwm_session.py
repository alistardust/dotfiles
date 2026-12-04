# skills/where-were-we/scripts/wwm_session.py
"""Session location and runtime gating for the where-were-we skill."""

from __future__ import annotations

import os
import re
from pathlib import Path

ENV_SESSION = "COPILOT_AGENT_SESSION_ID"
# Claude Code sets this in every Bash tool subprocess.
ENV_SESSION_CLAUDE = "CLAUDE_CODE_SESSION_ID"
COPILOT = "copilot"
CLAUDE = "claude"
# Session ids are opaque handles that land in a filesystem path. Anything that
# can traverse or escape is rejected outright rather than sanitized, because a
# "cleaned" id would silently read or write a different session's ledger, and
# reading the wrong session is exactly the confidently-wrong answer this skill
# exists to prevent. Must start alphanumeric so `..` and `.hidden` cannot match.
SESSION_ID = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$")


class SessionUnknown(Exception):
    """Raised when no session ID is available from any source."""


class InvalidSessionId(Exception):
    """Raised when a session ID could address a path outside session-state."""


class UnsupportedRuntime(Exception):
    """Raised when invoked outside Copilot CLI and Claude Code."""


def copilot_home() -> Path:
    return Path(os.environ["HOME"]) / ".copilot"


def claude_home() -> Path:
    return Path(os.environ["HOME"]) / ".claude"


def runtime() -> str | None:
    """Which host's sessions to read: COPILOT, CLAUDE, or None.

    A session variable decides first, because it says which host is actually
    running this command. Without one (an explicit --session from a plain
    shell), Copilot's layout wins over Claude Code's, which keeps the
    behaviour Copilot had before Claude Code support existed.
    """
    if os.environ.get(ENV_SESSION_CLAUDE):
        return CLAUDE
    if os.environ.get(ENV_SESSION) or (copilot_home() / "session-state").is_dir():
        return COPILOT
    if (claude_home() / "projects").is_dir():
        return CLAUDE
    return None


def store_path() -> Path:
    """Copilot's session database, or Claude Code's transcript folder."""
    if runtime() == CLAUDE:
        return claude_home() / "projects"
    return copilot_home() / "session-store.db"


def resolve_session_id(explicit: str | None = None) -> str:
    """Return the session ID to operate on.

    An explicit --session argument wins. The environment variable is the
    default. Nothing is guessed: if neither is available we refuse, because
    guessing which session the user means is the one failure that produces a
    confidently wrong summary.
    """
    if explicit:
        return explicit
    env_name = ENV_SESSION_CLAUDE if runtime() == CLAUDE else ENV_SESSION
    from_env = os.environ.get(env_name)
    if from_env:
        return from_env
    raise SessionUnknown(
        "No session ID available. Pass --session <id>, or run inside a "
        f"Copilot CLI or Claude Code session ({ENV_SESSION} or "
        f"{ENV_SESSION_CLAUDE} is set there)."
    )


def session_dir(session_id: str) -> Path:
    """Return the session-state directory for `session_id`, or refuse.

    Two independent checks, because either alone has been enough to fail
    elsewhere: the pattern rejects anything that could traverse, and the
    resolved path is then re-confirmed to sit under session-state so a symlink
    or an unusual platform rule cannot get past the pattern.

    Raises:
        InvalidSessionId: If the id is malformed or escapes session-state.
    """
    if not SESSION_ID.match(session_id or ""):
        raise InvalidSessionId(
            f"Refusing to use session id {session_id!r}: session ids may "
            "contain only letters, digits, dot, dash and underscore, and must "
            "start with a letter or digit."
        )
    root = session_root()
    path = root / session_id
    if root.resolve() not in path.resolve().parents:
        raise InvalidSessionId(
            f"Refusing to use session id {session_id!r}: it resolves outside {root}."
        )
    return path


def session_root() -> Path:
    """Where per-session state lives for the running host.

    Copilot: ~/.copilot/session-state/<id>/files/. Claude Code has no
    per-session folder of its own, so these skills use
    ~/.claude/session-files/<id>/.
    """
    if runtime() == CLAUDE:
        return claude_home() / "session-files"
    return copilot_home() / "session-state"


def ledger_path(session_id: str) -> Path:
    if runtime() == CLAUDE:
        return session_dir(session_id) / "ledger.md"
    return session_dir(session_id) / "files" / "ledger.md"


def is_copilot_runtime() -> bool:
    """True when this looks like a Copilot CLI session.

    Deliberately NOT `store_path().exists()`. The store being absent and the
    runtime being foreign are different failures with different correct
    responses:

      - foreign runtime  -> unsupported, refuse
      - store missing    -> degrade to ledger-only, say the history is missing

    Conflating them threw away every recorded fact precisely when the ledger was
    the only surviving source. Runtime is judged by the session-state layout and
    the environment variable, not by the database file.
    """
    return (
        bool(os.environ.get(ENV_SESSION)) or (copilot_home() / "session-state").is_dir()
    )


def is_supported_runtime() -> bool:
    return runtime() is not None


def has_store() -> bool:
    """Whether history is readable. Independent of runtime support."""
    return store_path().exists()
