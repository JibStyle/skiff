# Idea: Message metadata preambles

Status: deferred proposal, not implemented.

## Motivation

Allow an H2 message segment to contain persistent metadata that is visible and
editable in Markdown but excluded from the message sent to an LLM.

An initial use case is recording API usage alongside an assistant message. User
messages are user-generated and would not ordinarily receive an API usage
record.

## Representation

Agree on an explicit delimiter between the metadata preamble and message
content before implementation. Blank lines alone are ambiguous.

Prefer a readable representation with minimal markup. Consider collisions with
ordinary message content, Markdown navigation, and manual edits. Loaded
metadata must remain inert text, never executable state.

## Usage accounting considerations

API calls and transcript messages are not necessarily one-to-one:

- Answer usage includes the full input context, not just the latest message.
- Title generation is a separate call without its own assistant message.
- Future tool continuations may add multiple calls to an exchange.

Define how records associate with messages and how conversation totals avoid
double counting. Decide whether message records replace, supplement, or derive
from the conversation-level usage log.

## Scope boundary

Continue the current conversation-preamble usage log independently. This idea
does not change the current transcript grammar or implementation.
