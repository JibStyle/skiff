# Skiff

A lightweight Emacs LLM frontend emphasizing explicit human control.

## Status

Early Markdown chat prototype. A synthetic live demonstration verified
composition, approved buffer reading, explicit continuation, and follow-up
history. Two offline unit tests cover rejection and stale-source approval. Not
ready for general use; broader safety coverage remains pending.

## Requirements and configuration

Requires Emacs with `defvar-keymap`, `markdown-mode`, and `llm`.
Demonstrated with Emacs 31.1.90, markdown-mode 2.8, and llm 0.34.0.

Load `skiff.el` and configure `skiff-provider` externally, for example:

```emacs-lisp
(require 'llm-openai)
(setq skiff-provider
      (make-llm-openai :key (getenv "OPENAI_API_KEY")))
```

Credentials must remain outside project files.

## Usage

Run `M-x skiff` and explicitly select a source buffer. Opening makes no
API request. Compose at the end of the buffer, below the Draft heading.

- `C-c ! s`: send the draft or a follow-up.
- `C-c ! a`: approve one pending source read locally.
- `C-c ! r`: reject one pending source read.
- `C-c ! n`: send completed tool results in one continuation request.
- `C-c ! k`: end the conversation and attempt transport cancellation.

Approval checks source bounds/version and a 16000-character limit.
Only the selected source buffer's accessible text is available to the tool.
Approval records results locally; continuation sends them to the provider.
Failed or cancelled conversations must be replaced with a new conversation.

## Limitations

The transcript is editable, but edits do not update structured history.
Transcript protection is deferred. Do not edit across the Draft heading:
internal markers, not heading text, determine the draft boundary.

No shell execution, file edits, web search, or automatic request loops.
Persistence, streaming, and editable structured history are deferred.
Existing chat configurations remain independent and unchanged.
