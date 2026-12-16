# Agent Instructions

Read [Readme.adoc](Readme.adoc) for architecture, conventions, and build instructions.

## Repository Rules

- Write all documentation in AsciiDoc (`Readme.adoc`, `docs/*.adoc`). `AGENTS.md` is the only Markdown file allowed.
- Do not use ALL-CAPS filenames except `LICENSE`, `COPYING`, and `AGENTS.md`.
- Manage Ruby and tool versions through `mise` (`mise.toml`).
- Keep the reader zero-dependency vanilla HTML/CSS/JS and keep Asciidoctor running in `safe: :safe` mode.
