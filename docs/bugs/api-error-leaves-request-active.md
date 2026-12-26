# API error leaves Skiff request active after timer exception

## Summary

An OpenAI request made with a depleted account balance produced an unhandled
timer exception instead of a readable API error. Skiff retained its active
request handle and identity token. Running `skiff-cancel` successfully cleared
the stuck state.

## Environment

- Emacs 31.1.90 on Debian under WSL2.
- Installed dependencies: llm 0.34.0 and markdown-mode 2.8.
- Provider: `llm-openai`; chat model: `gpt-6.1-sol`.
- Latest Skiff accounting changes loaded using `eval-buffer`.
- `skiff-log-usage` was nil.
- No debugger backtrace or raw HTTP response was captured.

## Observed sequence

1. The OpenAI account balance reached $0.
2. A conversation containing the user message `hi` was sent.
3. Skiff inserted an empty Assistant section and began the request.
4. The following messages appeared:

```text
Skiff: collecting messages...done
Skiff: requesting assistant response...
Error running timer 'plz--respond': (wrong-type-argument char-or-string-p nil)
```

5. `skiff--request` and `skiff--request-token` remained non-nil.
6. `skiff-cancel` successfully cleared the active state.
7. After replenishing the account balance, the error stopped occurring.

A predecessor project sharing substantial source code also exhibited a similar
error under the depleted-balance condition. This suggests the failure predates
the new usage-accounting changes.

### Expected behavior

- Display a readable API error, including useful provider details when safe.
- Clear active request and temporary accounting state.
- Allow subsequent sends without requiring manual cancellation.
- Preserve user text and any partial response. Handling of the empty Assistant
  section remains a separate design decision.

### Diagnosis status

The depleted balance was the observed trigger. The precise exception site and
failed error-propagation path are unconfirmed.

The timer name alone does not establish whether the defect is in Skiff, llm,
plz, or their interaction. No HTTP status or provider error code should be
inferred without additional evidence.

### Suggested investigation and verification

- Trace unsuccessful streaming responses through plz, llm, and Skiff.
- Check whether an exception occurs before Skiff's error callback runs.
- Use synthetic error responses and offline tests where possible.
- Verify readable reporting, state cleanup, cancellation, and immediate resend,
  with usage logging both enabled and disabled.
- Avoid broad exception suppression that could conceal unrelated defects.
- Do not deplete an account or issue paid requests merely to reproduce.
- Redact credentials and sensitive content from any diagnostic captures.
