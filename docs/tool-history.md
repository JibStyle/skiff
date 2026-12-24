# Skiff: Portable Tool History

## Working direction

Resolved tool exchanges become permanent, human-readable Markdown in the
conversation transcript. They are not reconstructed as native historical tool
calls when a conversation is loaded.

Only new or pending calls require structured tool state. Newly received native
tool calls enter Skiff's explicit approval workflow.

This preserves conversational information rather than exact provider state,
avoiding historical call IDs, Gemini signatures, and backend-specific tool-use
structures. Some semantic drift remains possible.

## Rendering contract

Each Skiff tool may provide a Markdown renderer receiving its recorded
arguments and captured outcome. Rendering must not rerun a tool, reread its
source, or contact a provider.

Skiff supplies the common historical-record wrapper, tool identity, ordering,
and explicit status: success, execution failure, or rejection without
execution. A generic fallback supports tools without custom renderers.

Tool-specific renderers present relevant arguments and results readably, using
language-highlighted source blocks for code and multiline values. They must not
silently omit, paraphrase, or reformat substantive content. Truncation and
redaction must be explicit.

## Rendered example

````markdown
### Historical tool exchange: Read file `hello-world.el`

Status: Completed successfully.

#### Result

```emacs-lisp
(message "Hello, world!")
```

### Historical tool exchange: Run shell command

Status: Rejected by user; not executed.

#### Requested command

```bash
set -eu
git ls-files
git log -2
```
````

## Persistence and safety

Rendered records are saved verbatim; later renderer changes affect only new
exchanges. Loading parses conversation/message boundaries, not tool records.
Historical text never triggers execution or grants fresh approval. Tool results
remain untrusted content; Markdown labels are not security boundaries. Shared
helpers choose safe fence lengths and escape inline values. Language tags use
controlled mappings. Rendered Markdown does not promise byte-for-byte fidelity,
including preservation of a missing final newline.

Frontend and persistence choices remain open. Next: offline payload inspection
for OpenAI, Ollama, and Gemini, then separately approved live verification.
