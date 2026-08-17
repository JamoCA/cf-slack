# cf_dump

Vendored copy of Alexander Kwaschny's `cf_dump` custom tag, used by the
example pages under `examples/` in place of native `cfdump`, since native
`cfdump` does not report the underlying data type of a value (a Slack
timestamp coming back as a STRING rather than a NUMBER is exactly the kind
of thing this project's examples want to make visible).

- Source: https://github.com/kwaschny/cf_dump
- Author: Alexander Kwaschny
- License: MIT (see `LICENSE` in this directory)
- Retrieved: 2026-08-16, from the `master` branch, commit `f4a5ebfe9f8b16a35968a1359ef444d8432a1de2` (2025-09-17)

## Files

- `dump.cfm` - the tag implementation, retrieved unmodified from the
  upstream repository's `dump.cfm`. The file is named `dump.cfm` (not
  `cf_dump.cfm`) because that is the upstream repository's own filename,
  and CFML custom tag resolution requires it: invoking `<cf_dump ...>`
  makes the engine look for a file named `dump.cfm` (the `cf_` prefix is
  stripped) in the configured custom tag path. A file literally named
  `cf_dump.cfm` would not be found by that invocation.
- `LICENSE` - upstream's MIT license text, unmodified.

## Registration

Registered via `this.customTagPaths` in `examples/Application.cfc`, built
from `getCurrentTemplatePath()` (never `expandPath()`), so it resolves to
this project's own `customtags/` directory regardless of which subfolder
the requested page lives in. Adobe ColdFusion caches `customTagPaths` at
application start, so restart the CommandBox server after changing it.

## Usage in the examples

Every `<cf_dump>` call in `examples/postMessage.cfm` passes a `blacklist`
attribute naming the credential keys (`botToken,userToken,signingSecret,
clientSecret`), so tokens are suppressed from the dumped output even
though `cfSlack.getMemento()` already masks them. This is defense in
depth on pages that are likely to be screen-shared or pasted into a
question.
