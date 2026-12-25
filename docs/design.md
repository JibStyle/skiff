# Skiff: Conversation and Tool Design

## Transcript and persistence

Markdown is both the editable interface and persistent conversation history. H1
starts a conversation. H2 segments are User, Assistant, or Tool Calls. Tool
Calls maps to an ordinary user message when rebuilding history. Segments
alternate user-like/assistant; preserve empty assistant segments before
tool-only responses. Sending requires history ending in user input. Parse
message boundaries, not rendered tool records; validate before sending. Open a
transcript and resume by composing and sending a new user message. Normalize
assistant headings to H3 or deeper, leaving code blocks untouched. Do not
automatically reflow code, captured output, or permanent tool records. Optional
title generation is retained for future improvement.

## Requests and tool lifecycle

Each user send builds a fresh `llm` prompt from history and current tools.
Retain native call/result state through the handshake, which may span several
requests. Do not also insert rendered batches into that active native prompt.
Display each response's text before its tools, preserving call-list order.
Later continuation text becomes a new H2 Assistant segment after the batch.
Exact within-response text/call interleaving is not preserved by this adapter.
Pre-tool display inspects documented prompt structs but relies on tested
dependency timing: assistant text is appended before tool dispatch.
Discard native state on final response or cancellation; never restore it
from disk. Cancellation invalidates callbacks and approvals immediately.
Users manually clean up interrupted transcripts; cancellation cannot undo
execution or retract disclosure. Local persistence may contain sensitive data.

## Rendering and point-based control

Tool definitions may render every record state; Skiff supplies identity,
ordering, status, shared helpers, and a generic fallback.
Execution: awaiting approval, approved/executing, succeeded, failed, rejected.
Batch delivery: not transmitted, in progress, transmitted, uncertain.
Render from captured data only; never rerun tools or reread their sources.
Replace a record's subtree on transition; retain settled renders verbatim.
Renderer changes do not rewrite loaded history. Preserve substantive content;
label truncation/redaction. Use readable language-tagged blocks for multiline
data, safe fences, escaped inline values, and controlled language mappings.
Markdown does not promise byte fidelity, including missing final newlines.
Point selects a call, batch, or message; live state alone authorizes actions.
Ambiguous edits must block actions. Historical text never authorizes execution.
Approval/rejection resolves one call; neither automatically transmits results.
Point within any record selects its whole batch for explicit transmission.
Require an active handshake, every outcome captured, dependency collection
complete, no request in flight, and no prior or uncertain delivery.
Tool output remains untrusted regardless of message role or Markdown labels.

## Example transcript

```` markdown
# Example conversation
## User
What is in my repo?
## Assistant
Let me check.
## Tool Calls
Delivery status: transmitted.
### List files
Tool: `list_files`. Execution status: succeeded.
```text
foo.txt
bar.txt
```
## Assistant
The repo contains `foo.txt` and `bar.txt`.
## User
Thanks.
````
