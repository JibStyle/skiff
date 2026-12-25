# Skiff Tool-Use Plans

Tool execution is not currently implemented. This document records the intended
design, not existing behavior or a security guarantee.

## Transcript and persistence

Keep Markdown as the interface and persistent history. H1 delimits
conversations; H2 delimits messages. Generated headings are User, Assistant,
and Tools, but users may edit titles. Roles follow position, not heading text.

A Tools segment contains H3 tool records and occupies an ordinary user-message
position when rebuilding history. Preserve empty assistant segments before
tool-only responses. Subsequent assistant text starts another H2 segment.
Historical tool records are opaque text, independent of the executable
registry.

## Request lifecycle and control

Build a fresh `llm` prompt from ordinary history and current tool definitions
when sending new user input. Retain native calls/results during the active
handshake, which may span several API requests. Do not also append rendered
batches to that native prompt. Discard native state on completion/cancellation.

Display each response's text before its tools, preserving call-list order.
Exact text/call interleaving is not preserved by the common dependency
interface. Pre-tool display may inspect documented prompt structures;
dependency timing assumptions need isolated integration tests.

Point selects a call for approval/rejection or its whole batch for
transmission. Live state alone authorizes actions; loaded text never restores
approvals. Ambiguous transcript edits must block actions. Approval never sends
results. Transmit only when all outcomes are captured, dependency collection is
complete, no request is active, and delivery is neither completed nor
uncertain.

Cancellation immediately invalidates callbacks and approvals. It cannot undo
execution or retract disclosure. Users manually clean up interrupted
transcripts. Tools that read or modify external state need operation-specific
approval rules.

## Records and rendering

Execution states: awaiting approval, approved/executing, succeeded, failed, and
rejected without execution. Track batch delivery separately: not transmitted,
in progress, transmitted, or uncertain.

Tool definitions may render every state. Skiff supplies identity, ordering,
status, shared helpers, and a generic fallback. Replace record subtrees on
state transitions; retain settled renders verbatim. Never rerun tools or reread
their sources to render history. Renderer changes must not rewrite loaded
records.

Preserve substantive captured content; explicitly label redaction/truncation.
Use readable language-tagged blocks, safe fences, escaped inline values, and
controlled languages. Exclude records from automatic reflow. Markdown does not
promise byte fidelity. Tool output remains untrusted regardless of
labels/roles.

## Illustrative transcript

````markdown
# Repository inspection
## User
What files are here?
## Assistant
Let me check.
## Tools
Delivery status: transmitted.
### List files
Tool: `list_files`. Execution status: succeeded.
```text
foo.txt
bar.txt
```
## Assistant
There are two files: `foo.txt` and `bar.txt`.
````
