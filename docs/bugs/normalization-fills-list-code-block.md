# Response normalization collapses fenced code blocks inside list items

Status: Resolved

The fix fills prose in narrowed regions that exclude code blocks.
Regression tests pass for the reported reproduction.

## Summary

Response normalization fills a fenced code block embedded within a list item as
prose, collapsing its multiline formatting.

## Reproduction

1. Receive a backend response containing the Markdown below.
2. With filling enabled (`auto-fill-function` is non-nil), normalize the
   response using `skiff--conversation-normalize`.

### Trigger and expected result

The fenced code block should retain its line breaks and indentation:

````markdown
1. See the following code:
   ```json
   {
     "foo": "bar"
   }
   ```
   The code has such and such effect.
````

### Actual result

The code fence and code content are folded into the surrounding paragraph:

````markdown
1. See the following code: ```json { "foo": "bar" } ``` The code has such and
   such effect.
````

## Impact

Normalization destroys the fenced code block's Markdown structure and code
formatting. For languages where line breaks are significant, this could also
change the code's meaning or validity.

## Acceptance criteria

- Filling preserves fenced code blocks embedded within list items.
- Surrounding prose can still be filled normally.
- The supplied trigger retains its code fence, line breaks, and indentation.

## Environment

Exact reproduction versions have not been recorded. The README lists
development versions as Emacs 31.1.90, markdown-mode 2.8, and llm 0.34.0.
