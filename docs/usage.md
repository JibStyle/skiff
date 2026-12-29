# API usage logging

Usage logging is disabled by default. Enable `skiff-log-usage` to include
provider-reported usage in progress messages and record it in the current
conversation buffer. Save the transcript normally to retain its log.

## Format and customization

The log appears under a standalone `**API usage**` label before the first H2
message. Leave blank lines around the label. Its next nonblank content must be
the usage table. No HTML comment delimiters are used.

`skiff-usage-columns` selects and orders the recorded fields:

- `finished`: local completion time with timezone.
- `kind`: answer or titles.
- `outcome`: completed, failed, or cancelled.
- `model`: best-effort configured label, not a verified model ID.
- `input-tokens`, `output-tokens`, `total-tokens`.
- `elapsed-seconds`: locally measured duration.

Options are captured when sending. Changes apply to subsequent sequences. On
the next successful update, removed columns lose their historical data; new
historical columns are blank. No hidden copy retains discarded fields.

With no columns selected, a successful update removes the recognized table and
label. Echo-area reporting continues. Disabling `skiff-log-usage` instead
leaves existing logs untouched.

## Interpretation and limitations

Each row represents an answer or title call. The final data row is always
totals, even without a descriptive column. Do not delete it independently.

Missing counts are unknown, not zero. Token totals require both input and
output counts. Column totals sum known cells independently and can therefore be
incomplete. Elapsed totals sum rounded displayed values.

Usage availability depends on the provider and its llm implementation. Failures
and cancellation may incur charges without returning usage. These records are
not bills, spending limits, or verified accounting.

Logs are excluded from message history. Only selected fields are persisted, not
prompts, credentials, or raw API responses. Model labels and timestamps may
still reveal sensitive activity when transcripts are shared.

Updates occur when a sequence settles. An Emacs exit or dependency callback
failure may lose usage. Ambiguous or malformed logs are left untouched and
reported through progress messages. Historical text remains user-editable.

## Message metadata

Each logged send also records its answer usage under the assistant heading.
Automatic title usage joins that message's table; on-demand conversation
retitling remains conversation-log-only. Single-record message tables omit
totals; multiple-record tables include them.

The metadata block begins at the first nonblank line after the H2 heading with
`<!-- skiff:message-metadata -->` and ends with `<!-- /skiff:message-metadata
-->`, each on its own line. Everything inside is inert text excluded from
message history and title requests, even when logging is disabled. An
unterminated block prevents message collection.

Message records supplement the conversation log; conversation totals never sum
message tables. They describe API calls, including full input context, not
tokens attributable solely to the assistant's text. Failed or cancelled calls
are recorded with whatever usage is available.

Both locations use the preferences captured for the sequence. Existing message
tables are not migrated or backfilled. No selected columns means no new message
table. Both logs are written independently at settlement.
