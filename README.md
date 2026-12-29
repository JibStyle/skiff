# Skiff: human-controlled Markdown chat

Skiff is a lightweight Emacs LLM frontend built around editable Markdown.
Conversations are ordinary text: save them, search them, version them, share
them, or open them later and resume chatting. Multiple conversations can live
in one file, without a separate conversation database.

Streaming chat, provider selection, cancellation, optional response
normalization, and generated titles are implemented. Tool execution is planned;
see [tool-use plans](docs/tools.md).

## Requirements and setup

Install `markdown-mode` and `llm`, plus their dependencies. Development has
used Emacs 31.1.90, markdown-mode 2.8, and llm 0.34.0. Other versions and
provider combinations have not been comprehensively tested.

Add the checkout to `load-path` and configure a provider, for example:

```emacs-lisp
(add-to-list 'load-path (expand-file-name "~/repos/skiff"))
(require 'skiff)
(require 'llm-openai)
(setq skiff-providers
      '(("OpenAI" . (make-llm-openai :key (getenv "OPENAI_API_KEY")))))
```

Set credentials outside the repository. Provider entries contain trusted Lisp
expressions evaluated when selected. Configure options with `M-x
customize-group RET skiff`.

## Usage

Run `M-x skiff`, then `C-c .` to start a conversation. Compose under the User
heading and send with `C-c RET`. Opening a buffer makes no API request.

- `C-c RET`: send the conversation at point and stream its response.
- `C-c /`: cancel the active request, retaining any partial response.
- `C-c .`: start another conversation.
- `C-c ,`: select a provider for subsequent requests.

H1 headings delimit conversations; H2 headings delimit messages. Roles
alternate user/assistant by position, regardless of heading titles. Keep an odd
number of messages before sending; an empty final user message is allowed.
Message content headings should be H3 or deeper.

Save with ordinary Emacs file commands. Reopen the file in `markdown-mode` and
enable `skiff-mode` to resume. Edits to history affect subsequent requests.

## Options and limitations

- `skiff-system-prompt-file`: optional prompt file; nil disables it.
- `skiff-generate-titles`: disabled by default; optionally generates titles
  after each answer, making an extra request and replacing existing headings.
- `M-x skiff-generate-conversation-titles`: one request to retitle the current
  conversation and all messages, except a trailing empty User placeholder.
  Replaces manual titles.
- `skiff-generate-conversation-summary`: title requests also replace a labeled
  preamble summary; disabled by default, with no additional request.
- `skiff-message-title-length`: requested title length, not a hard limit.
- `skiff-normalize-responses`: demotes headings and optionally fills prose.
- Optional [API usage logging](docs/usage.md) records best-effort statistics in
  conversation preambles; disabled by default.

Each send transmits the selected conversation and configured system prompt.
On-demand title requests transmit all message contents; automatic title
requests also include the completed answer. There is no automatic history
reduction, token-budget enforcement, or spending cap. Provider charges and
privacy terms apply; local transcripts may also contain sensitive data.

Only one request sequence may run per buffer. Avoid editing active response
regions. Maintain document structure manually, especially after cancellation or
errors. No tool execution or multimodal UI is currently provided.
