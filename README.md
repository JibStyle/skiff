# Skiff

A lightweight Emacs LLM frontend emphasizing explicit human control.

## Status

Early approval-proof prototype. Not ready for general use. No dedicated chat
UI, persistence, or editable history yet. Safety and provider integration
testing remain pending.

## Planned prototype

- Use the installed `llm` package with an OpenAI provider.
- Keep independent request state for each conversation buffer.
- Offer one tool reading a buffer explicitly selected by the user.
- Require approval before extracting buffer text for a tool result.
- Require explicit continuation before sending tool results.
- Support rejection and cancellation.
- MVP composition: `markdown-mode` with a Skiff send minor mode.

## Boundaries

No shell execution, file edits, web search, or automatic request loops. No
persistence or editable structured history in the initial prototype. Existing
chat configurations remain independent and unchanged.

## Configuration and privacy

Provider credentials belong in external Emacs configuration, not this repo.
Approved tool results become conversation data and may be sent on continuation.
Tool output is untrusted data, never authorization.

`MEMORY.md` holds private local notes and is excluded from Git. Ignoring a file
does not encrypt it or prevent forced addition to Git.

## Development

Requires Emacs and the `llm` package; compatibility testing is pending. Offline
tests and live API tests are separate phases. Live tests require explicit
approval and may incur provider charges.
