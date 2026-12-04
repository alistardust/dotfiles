# Scripts and tools

The `python` section links `resume-tailor` and `clean_python_cache` into
`~/.local/bin`, so they run from anywhere. The two music tools are Python
packages installed from their own directories.

## scripts/resume-tailor

Tailors a markdown resume to a job posting with an LLM (Ollama first, then
Anthropic or OpenAI if keys are set). Output goes to
`~/Documents/agent-output/tailored/`.

| Command | Action |
|---------|--------|
| `resume-tailor <url>` | Scrape a posting from a URL |
| `resume-tailor ./posting.txt` | Read a posting from a file |
| `resume-tailor -` | Paste a posting, then `Ctrl-D` |
| `resume-tailor -n "company-role" <source>` | Set the output file name |
| `resume-tailor -f md,pdf <source>` | Only these formats (all: md, html, pdf, docx, txt) |

Settings: `RESUME_TAILOR_MODEL` (default `qwen2.5:32b`),
`RESUME_TAILOR_BACKEND` (`ollama`, `anthropic` or `openai`), `OLLAMA_HOST`.

## scripts/clean_python_cache

Removes `.pyc` files and `__pycache__` directories under the current directory.

## scripts/tidal-importer

Imports Soundiiz-format CSV playlists into Tidal. Install with
`pip install -e .` from its directory, then start with `tidal-importer login`.
Full usage: `scripts/tidal-importer/README.md`.

## tools/tuneshift

Keeps a local playlist library and distributes it to Tidal, Spotify and
YouTube Music. Start with `tuneshift login tidal` (or `spotify`, `ytmusic`).
Full usage: `tools/tuneshift/README.md`.
