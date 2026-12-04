# skills/where-were-we/scripts/wwm_claude_history.py
"""Bounded, read-only reads of Claude Code session transcripts.

Claude Code keeps no session database. Each session is one JSONL transcript at
~/.claude/projects/<project-dir>/<session-id>.jsonl. This module derives from
those files the same shapes wwm_history reads from the Copilot store, so the
rest of the skill does not care which host it runs under.

The transcript format is Claude Code's internal format, not a published
schema. Every read is defensive: a record that does not have the expected
shape is skipped, and a file that cannot be read at all raises
StoreUnavailable, which callers already degrade on (ledger only).
"""

from __future__ import annotations

import json
from datetime import datetime, timedelta, timezone
from functools import lru_cache
from pathlib import Path

import wwm_session
from wwm_history import (
    BUDGET_CHECKPOINT,
    BUDGET_CP_OVERVIEW,
    BUDGET_ORIGIN,
    BUDGET_RECENT,
    ORIGIN_TURNS,
    RECENT_COUNT,
    RECENT_PER_TURN,
    SESSION_LIMIT,
    SESSION_WINDOW_DAYS,
    StoreUnavailable,
    _cap,
)

# Tools whose input names a file the session changed.
FILE_TOOLS = {"Edit": "file_path", "Write": "file_path", "MultiEdit": "file_path",
              "NotebookEdit": "notebook_path"}
# User records that are harness plumbing, not something the user typed.
PLUMBING_PREFIXES = ("<local-command-", "<command-name>", "<command-message>",
                     "<task-notification>", "[Request interrupted")
SESSIONS_TIMESTAMP = "%Y-%m-%d %H:%M:%S"


def projects_dir() -> Path:
    return wwm_session.claude_home() / "projects"


def transcript_path(session_id: str) -> Path | None:
    """Return the transcript for `session_id`, or None if there is none.

    The id is validated by wwm_session before it reaches a path, so a
    traversal-shaped id never gets this far.
    """
    wwm_session.session_dir(session_id)  # validates the id, raises if unsafe
    root = projects_dir()
    if not root.is_dir():
        raise StoreUnavailable(f"No Claude Code projects directory at {root}")
    for path in root.glob(f"*/{session_id}.jsonl"):
        return path
    return None


def _records(path: Path) -> list[dict]:
    try:
        return _records_cached(str(path), path.stat().st_mtime_ns)
    except OSError as err:
        raise StoreUnavailable(f"Cannot read transcript {path}: {err}") from err


@lru_cache(maxsize=8)
def _records_cached(path: str, _mtime_ns: int) -> list[dict]:
    records: list[dict] = []
    with open(path, encoding="utf-8", errors="replace") as handle:
        for line in handle:
            try:
                record = json.loads(line)
            except ValueError:
                continue
            if isinstance(record, dict):
                records.append(record)
    return records


def _text_blocks(content: object) -> str:
    """Join the plain-text parts of a message, ignoring tools and thinking."""
    if isinstance(content, str):
        return content
    if not isinstance(content, list):
        return ""
    parts = [block.get("text", "") for block in content
             if isinstance(block, dict) and block.get("type") == "text"]
    return "\n".join(part for part in parts if part)


def _is_prompt(record: dict) -> bool:
    """True for a user message the user actually typed."""
    if record.get("type") != "user" or record.get("isSidechain") or record.get("isMeta"):
        return False
    if record.get("isCompactSummary"):
        return False
    message = record.get("message")
    if not isinstance(message, dict):
        return False
    content = message.get("content")
    if isinstance(content, list) and any(
        isinstance(block, dict) and block.get("type") == "tool_result" for block in content
    ):
        return False
    text = _text_blocks(content).strip()
    return bool(text) and not text.startswith(PLUMBING_PREFIXES)


def _turns(session_id: str) -> list[dict]:
    """Pair each typed prompt with the assistant text that answered it."""
    path = transcript_path(session_id)
    if path is None:
        return []
    turns: list[dict] = []
    for record in _records(path):
        if _is_prompt(record):
            turns.append({
                "turn_index": len(turns),
                "user_message": _text_blocks(record["message"].get("content")),
                "assistant_response": "",
            })
        elif turns and record.get("type") == "assistant" and not record.get("isSidechain"):
            message = record.get("message")
            if isinstance(message, dict):
                reply = _text_blocks(message.get("content"))
                if reply:
                    previous = turns[-1]["assistant_response"]
                    turns[-1]["assistant_response"] = (previous + "\n" + reply).strip()
    return turns


def _collect(turns: list[dict], budget: int, per_turn: int | None) -> list[dict]:
    # wwm_history._collect reads rows by key, so turn dicts work as rows.
    from wwm_history import _collect as collect_rows

    return collect_rows(turns, budget, per_turn)


def max_turn_index(session_id: str) -> int:
    turns = _turns(session_id)
    return turns[-1]["turn_index"] if turns else 0


def last_turn_index(session_id: str) -> int:
    """Highest turn index, or -1 when there are no turns (ledger semantics)."""
    turns = _turns(session_id)
    return turns[-1]["turn_index"] if turns else -1


def session_exists(session_id: str) -> bool:
    return transcript_path(session_id) is not None


def earliest_turns(session_id: str, budget: int = BUDGET_ORIGIN) -> list[dict]:
    rows = _turns(session_id)[:ORIGIN_TURNS]
    return _collect(rows, budget, per_turn=budget // max(1, ORIGIN_TURNS))


def recent_turns(
    session_id: str,
    budget: int = BUDGET_RECENT,
    count: int = RECENT_COUNT,
    per_turn: int = RECENT_PER_TURN,
) -> list[dict]:
    rows = list(reversed(_turns(session_id)[-count:]))
    return list(reversed(_collect(rows, budget, per_turn)))


def turns_after(
    session_id: str,
    after: int,
    budget: int = BUDGET_RECENT,
    per_turn: int = RECENT_PER_TURN,
) -> list[dict]:
    rows = [turn for turn in _turns(session_id) if turn["turn_index"] > after]
    return _collect(rows, budget, per_turn)


def latest_checkpoint(session_id: str, budget: int = BUDGET_CHECKPOINT) -> dict | None:
    """The newest compaction summary, standing in for a Copilot checkpoint.

    Claude Code writes a summary record when it compacts the conversation.
    It has no separate next-steps field, so the whole summary is the
    overview and next_steps stays empty.
    """
    path = transcript_path(session_id)
    if path is None:
        return None
    title = ""
    summary = ""
    for record in _records(path):
        if record.get("type") == "ai-title" and isinstance(record.get("aiTitle"), str):
            title = record["aiTitle"]
        elif record.get("isCompactSummary") and isinstance(record.get("message"), dict):
            summary = _text_blocks(record["message"].get("content"))
    if not summary:
        return None
    overview = _cap(summary, min(BUDGET_CP_OVERVIEW, budget))
    return {
        "title": title,
        "overview": overview,
        "next_steps": "",
        "important_files": "",
        "spent": len(overview),
    }


def session_files(session_id: str, limit: int = 8) -> list[str]:
    """Most recently changed files, newest first, from Edit/Write tool calls."""
    path = transcript_path(session_id)
    if path is None:
        return []
    seen: list[str] = []
    for record in reversed(_records(path)):
        if record.get("type") != "assistant" or record.get("isSidechain"):
            continue
        message = record.get("message")
        content = message.get("content") if isinstance(message, dict) else None
        if not isinstance(content, list):
            continue
        for block in reversed(content):
            if not isinstance(block, dict) or block.get("type") != "tool_use":
                continue
            key = FILE_TOOLS.get(block.get("name", ""))
            tool_input = block.get("input")
            if key and isinstance(tool_input, dict):
                file_path = tool_input.get(key)
                if isinstance(file_path, str) and file_path not in seen:
                    seen.append(file_path)
                    if len(seen) >= limit:
                        return seen
    return seen


def _window_start(days: int, now: str | None) -> datetime:
    anchor = (datetime.strptime(now, "%Y-%m-%d").replace(tzinfo=timezone.utc)
              if now else datetime.now(timezone.utc))
    return anchor - timedelta(days=int(days))


def _session_summary(path: Path) -> dict:
    """id, cwd, branch, title and last update for one transcript."""
    cwd = branch = title = None
    for record in _records(path):
        if cwd is None and isinstance(record.get("cwd"), str):
            cwd = record["cwd"]
            branch = record.get("gitBranch") if isinstance(record.get("gitBranch"), str) else None
        if record.get("type") == "ai-title" and isinstance(record.get("aiTitle"), str):
            title = record["aiTitle"]
    updated = datetime.fromtimestamp(path.stat().st_mtime, tz=timezone.utc)
    return {
        "id": path.stem,
        # Transcripts carry no repository; the working directory's name is
        # the closest stand-in for Copilot's owner/repo column.
        "repository": Path(cwd).name if cwd else None,
        "cwd": cwd,
        "branch": branch,
        "summary": title,
        "updated_at": updated.strftime(SESSIONS_TIMESTAMP),
    }


def _transcripts_in_window(days: int, now: str | None) -> list[Path]:
    root = projects_dir()
    if not root.is_dir():
        raise StoreUnavailable(f"No Claude Code projects directory at {root}")
    start = _window_start(days, now).timestamp()
    try:
        paths = [path for path in root.glob("*/*.jsonl")
                 if wwm_session.SESSION_ID.match(path.stem) and path.stat().st_mtime >= start]
    except OSError as err:
        raise StoreUnavailable(str(err)) from err
    return sorted(paths, key=lambda path: path.stat().st_mtime, reverse=True)


def recent_sessions(
    days: int = SESSION_WINDOW_DAYS,
    limit: int = SESSION_LIMIT,
    now: str | None = None,
) -> list[dict]:
    return [_session_summary(path) for path in _transcripts_in_window(days, now)[:limit]]


def count_sessions_in_window(
    days: int = SESSION_WINDOW_DAYS, now: str | None = None
) -> int:
    return len(_transcripts_in_window(days, now))
