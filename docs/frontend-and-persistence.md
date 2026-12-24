# Frontend and persistence design options

Three strategies remain under consideration; no decision has been made.

## Markdown mode (currently favored)

- Preserve Markdown rendering, outline navigation, and language-specific
  code-block highlighting already used heavily in `my-gpt`.
- Prefer composing directly in the transcript if practical, to minimize
  buffer/window management.
- Explore HTML comments for embedded machine-readable metadata. `my-gpt`
  already uses an HTML comment for a minor-mode cookie.
- Markdown as both UI and persistence remains under consideration;
  separate JSON persistence is an option, not an agreed requirement.
- Explore heading demotion versus non-heading message separators.
- If headings are transformed for display, consider how to preserve original
  content without irreversible postprocessing.
- Metadata parsing must distinguish document structure from message content.

## Org mode

- Use Org headings and properties for structure and metadata, with Markdown
  message content inside source blocks.
- Could avoid demoting Markdown headings and reduce output postprocessing.
- Concerns: metadata screen space, source-block escaping and lossless
  round trips, editing ergonomics, and keeping document content inert.
- Would need to verify Markdown editing and display against current needs.

## Specialized frontend

- Derive from `special-mode`, with command-driven navigation, hidden metadata,
  a structured model, potentially JSON persistence, and a Markdown composer.
- Offers explicit control over tool state and conversation operations.
- Concerns: more custom UI/controller work and separate composition buffers.
- `special-mode` does not automatically provide Markdown rendering, outline
  navigation, or language-specific code highlighting. Reimplementing these
  would be undesirable.

## Cross-cutting considerations

- Model, presentation, and provider translation can be conceptually separate
  even if a Markdown document is the sole persisted artifact.
- Markdown is a text-content convention, not a required API transport format.
  Its current utility justifies exploration, but future non-text content
  should not be assumed to fit naturally.
- Persisted tool records need identifiers, ordering, arguments, results, and
  distinct approval, execution, and transmission states.
- Loading may restore historical approvals and completed tool results, but must
  not execute tools, authorize new executions, or contact the provider.
- Historical edits and interrupted conversations need explicit semantics.
- Review `my-gpt.el` before committing to a design or rewriting Skiff.
