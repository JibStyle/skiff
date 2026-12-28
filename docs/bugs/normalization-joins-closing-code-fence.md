# Response normalization joins a closing code fence to a list item

Status: Resolved

The fix fills prose in narrowed regions that exclude code blocks.
Regression tests pass for the reported reproduction.

## Summary

`skiff--conversation-normalize` joins a closing code fence onto the preceding
line when a response ends with a fenced code block whose last content line is a
list item.

This changes the response content and leaves the fenced code block
unterminated.

## Steps to reproduce

1. Receive a backend response containing exactly the following content, with
   the code block at the end of the message:

````markdown
Paragraph.

```
- Foo
```
````

2. Normalize the response using `skiff--conversation-normalize`.

## Expected result

The closing fence remains on its own line, preserving the code block:

````markdown
Paragraph.

```
- Foo
```
````

## Actual result

The closing fence is appended to the list-item line:

````markdown
Paragraph.

```
- Foo ```
````

## Impact

Normalization corrupts valid Markdown. Because the closing fence is no longer
recognized, subsequent transcript content may render as code.

## Environment and investigation notes

- Exact Emacs, markdown-mode, and llm versions: not supplied.
- Whether reproduction requires `auto-fill-function`: not yet established.
- Root cause and scope beyond this example: not yet established.
