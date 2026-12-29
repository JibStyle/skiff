# Message metadata preambles

Status: implemented for API usage.

H2 messages may begin with an inert metadata block delimited by standalone
`<!-- skiff:message-metadata -->` and `<!-- /skiff:message-metadata -->`
comments. Message collection excludes it.

Logged sends copy their answer and automatic-title records into the assistant
message. Conversation logging remains independent and supplies conversation
totals. See [API usage logging](usage.md) for behavior and limitations.

No metadata editing UI, historical migration, or general-purpose metadata
serialization is provided.
