# cfSlack - Design Specification

Date: 2026-08-16
Author: James Moberg (Sunstar Media)
Status: Approved design, ready for implementation planning
Repository (target): https://github.com/JamoCA/cf-Slack

## 1. Overview

A single ColdFusion component that wraps the current Slack Web API for outbound
calls. It replaces an unmaintained 2017-era library whose endpoints, transport,
and authentication approach have all been retired by Slack.

### Goals

1. One CFC. No sub-component tree, no inheritance chain.
2. Current Slack Web API endpoints only. Nothing deprecated or removed.
3. Bearer-token authentication in the request header.
4. Runs identically on Adobe ColdFusion 2016 through 2025 and Lucee 5 and 6.
5. Predictable return contract that never throws for API-level failures.
6. Verified against a real Slack workspace before release.

### Non-goals for this project

- Inbound handling (signing-secret verification, Events API, slash commands,
  interactivity). Deferred to a follow-up project. Configuration slots are
  reserved now so adding it later is not a breaking change.
- OAuth v2 distribution flow. Single-workspace tokens only.
- File uploads. `files.upload` is deprecated in favor of a three-step external
  upload flow that warrants its own design.
- Incoming webhooks, `search.*`, `admin.*`.
- Socket Mode / RTM. Requires a persistent WebSocket client, which CFML has no
  support for. Not implementable, not deferred.
- BoxLang. Not a support target.

### Relationship to prior art

This is a clean-room implementation. An unmaintained third-party library
(`coldfumonkeh/cfslack`, v1.0.2, 2017) was read solely to build a coverage
checklist so the new work would not have gaps. No code is carried over. Its
implementation is explicitly what this project rejects:

- Tokens passed as `?token=` query-string parameters (Slack has since
  deprecated query-string tokens in favor of the `Authorization` header).
- All requests issued as GET, including writes.
- Parameters concatenated into the URL with no encoding of any kind.
- No inspection of the `ok` flag, HTTP status, or rate-limit responses.
- 18 of its methods target `channels.*`, which Slack has retired entirely.

The reference source lives in `_source/` locally and is gitignored. It is never
committed and never ships.

## 2. Repository layout

```
cf-Slack/
	cfSlack.cfc                        the component
	box.json
	server.json
	README.md
	LICENSE
	.gitignore                         includes _source/ and slack.properties.cfm
	slack-app-manifest.yml
	customtags/
		dump.cfm                       vendored, with LICENSE and attribution
	examples/
		Application.cfc                registers customTagPaths
		postMessage.cfm
	tests/
		Application.cfc
		runner.cfm
		slack.properties.cfm.template  committed, empty values
		slack.properties.cfm           gitignored, real credentials
		specs/
			requestSpec.cfc            mocked: transport, auth, encoding, errors
			methodsSpec.cfc            mocked: per-endpoint URL and payload
			liveSpec.cfc               opt-in: real workspace calls
	matrix/
		run-matrix.ps1                 starts each engine, collects results
```

## 3. Configuration

```cfc
variables.slack = new cfSlack(
	botToken      = "xoxb-...",                  // required for bot-token methods
	userToken     = "xoxp-...",                  // optional
	signingSecret = "",                          // stored, unused until inbound project
	clientID      = "",                          // stored, unused until OAuth
	clientSecret  = "",                          // stored, unused until OAuth
	jsonUtil      = "",                          // optional, see section 5
	baseURL       = "https://slack.com/api/",
	timeout       = 30,
	userAgent     = "cfSlack/1.0.0"
);
```

`signingSecret`, `clientID`, and `clientSecret` are accepted and stored but read
by nothing in this version. They exist so the deferred inbound and OAuth work
does not force a constructor change.

### getMemento()

Returns configuration as an ordered struct with all secrets masked to their last
four characters (`xoxb-...4f2a`). A `cfdump` or `cf_dump` of the object must
never print a live token.

### Token selection

Bot token is the default. Three classes of method:

| Class | Behavior |
|---|---|
| Bot only | Uses `botToken`. The default for everything not listed below. |
| User only | Uses `userToken`. Applies to `usersSetPresence`, `usersIdentity`, `usersProfileSet`, `dndSetSnooze`, `dndEndSnooze`, `dndEndDnd`. If no user token is configured, returns a synthesized `["ok": false, "error": "missing_user_token"]` without making a network call. |
| Either | Accepts `useUserToken = false`. Applies to `chatPostMessage`, `chatUpdate`, `chatDelete`, `authTest`. |

If the required token for a call is empty, the method returns
`["ok": false, "error": "missing_bot_token"]` or `"missing_user_token"` rather
than sending an unauthenticated request.

## 4. Request layer

Two public plumbing methods. Every wrapper method is a thin delegate to
`callAPI()`, and `callAPI()` is the only caller of `sendHTTP()`.

```cfc
public struct function callAPI(
	required string endpoint,          // "chat.postMessage"
	struct params      = [:],
	string tokenType   = "bot",        // "bot" | "user"
	array jsonParams   = []            // param keys requiring JSON encoding
)

public struct function sendHTTP(
	required string endpointURL,
	required string token,
	required struct formFields
)
```

Both are public deliberately:

- `callAPI()` is a documented escape hatch. Any Slack endpoint this library does
  not wrap is still reachable without forking.
- `sendHTTP()` is the mocking seam. Specs replace it with MockBox and inspect
  `$callLog()` to assert on the exact wire payload. Keeping it public avoids any
  dependence on mocking private methods.

### Body encoding

Requests are `POST` with `Content-Type: application/x-www-form-urlencoded`, one
`cfhttpparam type="formfield"` per parameter.

This is the central correctness decision. A form field is a string by
definition, so there is no type inference step and Adobe ColdFusion's
`serializeJSON()` numeric coercion cannot reach scalar parameters at all. A
message timestamp such as `1755394821.000300` survives intact. Slack accepts
form-encoded bodies for every endpoint in scope.

Only genuinely complex parameters are JSON-encoded, as a string value inside the
form body, which is how Slack documents them: `blocks`, `attachments`, `view`,
`metadata`, `unfurls`.

### HTTP call

```cfc
cfhttp(
	method      = "POST",
	url         = arguments.url,
	charset     = "utf-8",
	getAsBinary = "never",
	timeout     = variables.timeout,
	throwOnError = false,
	result      = "local.httpResult"
) {
	cfhttpparam( type="header", name="Authorization", value="Bearer " & arguments.token );
	cfhttpparam( type="header", name="User-Agent", value=variables.userAgent );
	// one formfield per key in arguments.formFields
}
```

`getAsBinary="never"` is mandatory. Adobe ColdFusion can return `fileContent`
as a binary object when it does not recognize the response as text, which breaks
`deserializeJSON()` intermittently depending on Slack's response headers.

`cfhttp()` is used, not `new http()`.

### Response contract

Every method returns a struct. Nothing throws for an API-level failure.

| Condition | Returned struct |
|---|---|
| HTTP 200, valid JSON | Slack's deserialized response verbatim. `ok` is Slack's own. |
| HTTP 429 | `["ok": false, "error": "ratelimited", "retryAfter": <Retry-After seconds>, "statusCode": 429]` |
| HTTP 4xx or 5xx | `["ok": false, "error": "http_error", "statusCode": <n>, "raw": <body>]` |
| Connection failure or timeout | `["ok": false, "error": "connection_failure", "detail": <cfhttp statuscode text>]` |
| HTTP 200, unparseable body | `["ok": false, "error": "invalid_response", "raw": <body>]` |
| Required token not configured | `["ok": false, "error": "missing_bot_token"]` or `"missing_user_token"` |

Successful responses are passed through untouched, so `response_metadata`,
`warning`, and every documented field arrive exactly as api.slack.com describes
them.

### Rate limiting

No automatic retry. A 429 surfaces as the struct above with `retryAfter` set
from the `Retry-After` response header. The caller decides whether to sleep,
queue, or abandon.

Rationale: `chat.postMessage` is Tier 1 and Slack can request waits of 30
seconds or more. Sleeping inside a web request thread risks hanging a page load
or tripping the CF request timeout, and it hides the signal that calling code is
looping too aggressively.

## 5. Serialization seam

Complex parameters pass through a serialization seam with two implementations,
selected at construction:

```cfc
// 1. nothing supplied - internal fallback builder, no dependency
new cfSlack( botToken = t );

// 2. dot path - instantiated once during init()
new cfSlack( botToken = t, jsonUtil = "lib.JSONUtil" );

// 3. instance - injected and reused
new cfSlack( botToken = t, jsonUtil = application.jsonUtil );
```

The `jsonUtil` argument accepts either a component path (string) or an already
instantiated component (object), resolved once in `init()`.

When supplied, complex parameters serialize through JSONUtil with its
string-preserving option enabled, so string values that look numeric stay
quoted. When it is not supplied, an internal recursive builder walks the
structure and quotes every scalar unless explicitly marked numeric.

The problem this solves: Adobe ColdFusion's native `serializeJSON()` converts
numeric-looking strings into JSON numbers. A Block Kit element such as

```cfc
[ "type": "mrkdwn", "text": "90210" ]
```

serializes to `{"type":"mrkdwn","text":90210}` on Adobe ColdFusion, which Slack
rejects or renders incorrectly, while working correctly on Lucee. Native
`serializeJSON()` is therefore never called on request payloads.

Implementation note: JSONUtil's exact argument names must be confirmed against
the actual source before writing code against it, not assumed.

## 6. Argument handling

### Naming

Arguments keep Slack's snake_case names exactly as documented: `thread_ts`,
`unfurl_links`, `link_names`, `trigger_id`, `reply_broadcast`. What appears in
Slack's documentation is what the caller types.

### Unsupplied arguments are not transmitted

Optional arguments have no defaults. The payload is assembled with
`structKeyExists( arguments, "x" )`, so any argument the caller did not pass is
absent from the request and Slack's own documented default applies.

This is a behavior correction, not a stylistic one. Defaulting optional
arguments in the method signature causes them to be transmitted on every call,
silently overriding Slack's defaults for link handling, unfurling, and parsing.

### Booleans

Booleans are converted to the literal strings `"true"` and `"false"` through a
private helper using a ternary:

```cfc
private string function boolToString( required boolean value ) {
	return arguments.value ? "true" : "false";
}
```

Implicit stringification is not acceptable and neither is `javacast()`. Adobe
ColdFusion stringifies a boolean to `YES` / `NO` while Lucee produces
`true` / `false`, so an unconverted boolean sends `link_names=YES` to Slack from
Adobe and `link_names=true` from Lucee. Every boolean parameter passes through
`boolToString()`.

### Block Kit

`blocks`, `attachments`, `view`, `metadata`, and `unfurls` accept either form:

```cfc
// native CFML - serialized through the seam
slack.chatPostMessage(
	channel = "C123",
	text    = "Deploy finished",
	blocks  = [
		[ "type": "section", "text": [ "type": "mrkdwn", "text": "*Deploy* finished" ] ],
		[ "type": "context", "elements": [ [ "type": "mrkdwn", "text": "build 90210" ] ] ]
	]
);

// pre-built JSON string - sent verbatim, untouched
slack.chatPostMessage( channel = "C123", text = "Deploy finished", blocks = jsonString );
```

The discriminator is `isSimpleValue()`. A simple value is assumed to be JSON
already. Anything else goes through the serialization seam.

`text` remains optional but the documentation states that Slack uses it as the
notification fallback when `blocks` is present, and that omitting it produces
blank notifications.

### Deprecated arguments

- `as_user` is not implemented. Slack ignores it under granular bot scopes, and
  a parameter that silently does nothing is worse than an absent one.
- `username`, `icon_url`, and `icon_emoji` are implemented. They still function,
  but only when the app holds the `chat:write.customize` scope, which the
  docblocks state.
- `attachments` is implemented and marked legacy in the docblocks, directing
  readers to `blocks`.

### Struct literals

Ordered struct literals (`[ "key": value ]`, empty as `[:]`) are used
throughout. Beyond style, deterministic key order is what makes the mocked
specs able to assert on an exact payload string.

## 7. Method surface

50 wrapper methods. Method names are the Slack endpoint with the dots removed
and the following character uppercased, so every method maps directly to its
api.slack.com documentation page. `chat.postMessage` becomes `chatPostMessage`,
`users.profile.get` becomes `usersProfileGet`, and
`chat.scheduledMessages.list` becomes `chatScheduledMessagesList`.

### chat (10)

| Method | Endpoint | Token | JSON params |
|---|---|---|---|
| `chatPostMessage` | `chat.postMessage` | bot or user | blocks, attachments, metadata |
| `chatPostEphemeral` | `chat.postEphemeral` | bot | blocks, attachments |
| `chatUpdate` | `chat.update` | bot or user | blocks, attachments, metadata |
| `chatDelete` | `chat.delete` | bot or user | |
| `chatMeMessage` | `chat.meMessage` | bot | |
| `chatGetPermalink` | `chat.getPermalink` | bot | |
| `chatScheduleMessage` | `chat.scheduleMessage` | bot | blocks, attachments, metadata |
| `chatDeleteScheduledMessage` | `chat.deleteScheduledMessage` | bot | |
| `chatScheduledMessagesList` | `chat.scheduledMessages.list` | bot | |
| `chatUnfurl` | `chat.unfurl` | bot | unfurls |

### conversations (18)

| Method | Endpoint | Token |
|---|---|---|
| `conversationsArchive` | `conversations.archive` | bot |
| `conversationsClose` | `conversations.close` | bot |
| `conversationsCreate` | `conversations.create` | bot |
| `conversationsHistory` | `conversations.history` | bot |
| `conversationsInfo` | `conversations.info` | bot |
| `conversationsInvite` | `conversations.invite` | bot |
| `conversationsJoin` | `conversations.join` | bot |
| `conversationsKick` | `conversations.kick` | bot |
| `conversationsLeave` | `conversations.leave` | bot |
| `conversationsList` | `conversations.list` | bot |
| `conversationsMark` | `conversations.mark` | bot |
| `conversationsMembers` | `conversations.members` | bot |
| `conversationsOpen` | `conversations.open` | bot |
| `conversationsRename` | `conversations.rename` | bot |
| `conversationsReplies` | `conversations.replies` | bot |
| `conversationsSetPurpose` | `conversations.setPurpose` | bot |
| `conversationsSetTopic` | `conversations.setTopic` | bot |
| `conversationsUnarchive` | `conversations.unarchive` | bot |

`conversationsList` takes a `types` argument
(`public_channel,private_channel,mpim,im`). This unified set is what replaced
the separate `channels.*`, `groups.*`, `im.*`, and `mpim.*` families.

### users (8)

| Method | Endpoint | Token |
|---|---|---|
| `usersInfo` | `users.info` | bot |
| `usersList` | `users.list` | bot |
| `usersLookupByEmail` | `users.lookupByEmail` | bot |
| `usersGetPresence` | `users.getPresence` | bot |
| `usersSetPresence` | `users.setPresence` | user |
| `usersIdentity` | `users.identity` | user |
| `usersProfileGet` | `users.profile.get` | bot |
| `usersProfileSet` | `users.profile.set` | user |

### views (4)

| Method | Endpoint | Token | JSON params |
|---|---|---|---|
| `viewsOpen` | `views.open` | bot | view |
| `viewsUpdate` | `views.update` | bot | view |
| `viewsPush` | `views.push` | bot | view |
| `viewsPublish` | `views.publish` | bot | view |

### dnd (5)

| Method | Endpoint | Token |
|---|---|---|
| `dndInfo` | `dnd.info` | bot |
| `dndTeamInfo` | `dnd.teamInfo` | bot |
| `dndSetSnooze` | `dnd.setSnooze` | user |
| `dndEndSnooze` | `dnd.endSnooze` | user |
| `dndEndDnd` | `dnd.endDnd` | user |

### team, emoji, bots, auth (5)

| Method | Endpoint | Token |
|---|---|---|
| `teamInfo` | `team.info` | bot |
| `teamProfileGet` | `team.profile.get` | bot |
| `emojiList` | `emoji.list` | bot |
| `botsInfo` | `bots.info` | bot |
| `authTest` | `auth.test` | bot or user |

### Endpoints deliberately absent

| Endpoint family | Reason |
|---|---|
| `channels.*`, `groups.*`, `im.*`, `mpim.*` | Retired by Slack. Replaced by `conversations.*`. No aliases are provided, because a familiar name that behaves subtly differently is worse than a missing one. |
| `dialog.open` | Superseded by `views.open` and Block Kit modals. |
| `rtm.*` | Replaced by Socket Mode, which needs a persistent WebSocket. Not implementable in CFML. |
| `apps.permissions.*` | Slack cancelled the Workspace Apps beta. Endpoints removed. |
| `files.*` | `files.upload` deprecated in favor of a three-step external upload flow. Separate design. |
| `search.*`, `admin.*`, `usergroups.*` | Out of scope. Reachable via `callAPI()`. |

### Pagination

`conversationsList`, `conversationsHistory`, `conversationsReplies`,
`conversationsMembers`, and `usersList` are cursor-paginated. The library does
not auto-paginate. `response_metadata.next_cursor` is returned verbatim and the
README documents the cursor loop.

Auto-pagination would hide an unbounded number of rate-limited calls behind a
single method call, contradicting the decision to surface rate limits rather
than absorb them.

## 8. Testing

TestBox 4.x, pinned in `box.json` as `"testbox": "^4.5.0"`. TestBox 5 and later
use arrow functions, which Adobe ColdFusion 2016 cannot parse.

### requestSpec.cfc - mocked plumbing

Mocks `sendHTTP` and asserts on the captured arguments:

- `Authorization` header is exactly `Bearer <token>`.
- Correct token selected per method class.
- `missing_bot_token` / `missing_user_token` returned with no network call.
- Booleans serialize as `"true"` / `"false"`, never `YES` / `NO`.
- Timestamps transmit as unmodified strings.
- Unsupplied optional arguments are absent from the form fields.
- Complex parameters are JSON-encoded strings, scalars are not.
- Synthesized responses for 429, 4xx, 5xx, timeout, and unparseable bodies.
- `retryAfter` populated from the `Retry-After` header.
- `getMemento()` masks every secret.

### methodsSpec.cfc - per-endpoint

One assertion set per wrapper method: correct endpoint string, required
arguments enforced, correct `jsonParams`, correct token class. Cheap to write
and it is what catches a typo such as `conversation.list`.

### liveSpec.cfc - opt-in

Real calls against the dedicated workspace. Self-skips via TestBox's `skip`
argument when `slack.properties.cfm` holds empty tokens, so a fresh clone and
the matrix run both stay green. Covers `authTest`, posting to a test channel,
updating and deleting that message, `conversationsList`, `usersList`, and a
Block Kit post. Cleans up after itself.

### Assertion style

Assertions are made on the outgoing wire payload as strings, not on deserialized
structs:

```cfc
expect( formFields.ts ).toBe( "1755394821.000300" );
expect( formFields.link_names ).toBe( "true" );
```

A struct-level assertion passes on both engines even when the wire format is
wrong. That is how this class of bug survives a green suite.

### MockBox notes

- `$count( "method" )` returns -1, not 0, for a method never registered with
  `$()`. Register a bare `slack.$( "methodName" );` in `beforeEach` when a spec
  asserts zero calls.
- `$throws()` and `$callback()` silently no-op on a void-returning mocked
  method. Use the `$( method = "x", throwException = true, throwType = "...",
  throwMessage = "..." )` form instead.

## 9. Engine matrix

Seven CommandBox servers:

| Engine | Note |
|---|---|
| `adobe@2016` | Primary production target |
| `adobe@2018` | |
| `adobe@2021` | |
| `adobe@2023` | |
| `adobe@2025` | Requires `javaVersion=openjdk17`, otherwise fails at startup with `UnsupportedClassVersionError` |
| `lucee@5` | |
| `lucee@6` | |

`matrix/run-matrix.ps1` starts each server on its own port, runs the TestBox
JSON reporter, tears the server down, and collects results into one table.

Rules for the runner:

- Use `--!saveSettings` so throwaway servers cannot write back into
  `server.json`.
- Use `directory=`, not `webroot=`, which is silently ignored.
- Clean up with `box server forget name=<name> --force`. A stopped Lucee server
  can hold a lock on its own log file; kill the orphaned runwar process first if
  `forget` fails.
- Verify the engine actually running by checking for the **absence** of
  `server.lucee.version` before believing an Adobe version string. Lucee reports
  `2016,0,03,300357` for `server.coldfusion.productversion` and will otherwise
  masquerade as Adobe ColdFusion 2016 in the results.
- The live suite self-skips during matrix runs.

What the matrix exists to catch: boolean `YES` / `NO` divergence, native
`serializeJSON()` numeric coercion, `[:]` literal support on 2016, ordered
struct key order surviving JSON encoding, and any accidental reliance on
array-pass-by-reference (Adobe passes arrays by value at method boundaries,
Lucee by reference).

## 10. Adobe ColdFusion 2016 compatibility rules

Constraints the implementation must respect. Each has been observed to fail in
practice, not merely theorized.

1. No arrow functions. TestBox 4.x for that reason.
2. No IIFEs. Use `arrayEach()` for per-iteration closure capture.
3. `var` only inside a function body, never at template level.
4. Never name a local variable after a CFML scope (`url`, `form`, `request`).
   Lucee does not shadow the scope and the bare reference resolves to the scope
   struct. Use `endpointURL`, not `url`.
5. Construct components with arguments in the first parentheses
   (`new cfSlack( argumentCollection = args )`). Never chain
   `new X().init( args )`, which invokes `init()` twice on Adobe.
6. Do not dot-access a reserved word after a subscript. Use `arr[i]["break"]`.
7. Never pass an array to a method expecting it to be mutated. Adobe passes
   arrays by value.
8. No `try` / `catch` nested inside a `finally`. It crashes the Lucee 5
   bytecode compiler with a bare NullPointerException naming nothing you wrote.
9. Do not declare two nested named function statements with the same name in one
   component method, even inside sibling closures. Use function expressions
   assigned to locals.
10. `left( s, 0 )` and `right( s, 0 )` throw on both engines. Guard slice
    positions.
11. Tabs for indentation.
12. Operators: `eq`, `neq`, `lt`, `gt`, `lte`, `gte`, `contains` for
    comparisons; `&&`, `||`, `!` for logic.
13. Length-truthy checks: `!len( s )` and `len( s )`, not `s eq ""`.
14. ASCII-7 source only. No em dashes, smart quotes, or other Unicode glyphs.
15. Resolve application-root paths with
    `getDirectoryFromPath( getCurrentTemplatePath() )` inside `Application.cfc`,
    never `expandPath()`.

## 11. Slack app configuration

`slack-app-manifest.yml` ships in the repository so the app can be created in a
single step via "Create an app > From an app manifest", and so the required
scopes are a checked-in record rather than a README checklist.

```yaml
display_information:
  name: cfSlack
  description: CFML client for the Slack Web API
settings:
  org_deploy_enabled: false
  socket_mode_enabled: false
features:
  bot_user:
    display_name: cfSlack
    always_online: false
oauth_config:
  scopes:
    bot:
      - chat:write
      - chat:write.public
      - chat:write.customize
      - links:write
      - channels:read
      - channels:history
      - channels:join
      - channels:manage
      - groups:read
      - groups:history
      - groups:write
      - im:read
      - im:history
      - im:write
      - mpim:read
      - mpim:history
      - mpim:write
      - users:read
      - users:read.email
      - users.profile:read
      - team:read
      - emoji:read
      - dnd:read
    user:
      - dnd:write
      - users:write
      - users.profile:write
      - identity.basic
```

### Setup sequence, as documented in the README

1. Create the app from the manifest at api.slack.com/apps.
2. Install it to the workspace.
3. Copy the bot token (`xoxb-`) and the signing secret.
4. Copy the user token (`xoxp-`) if user-token methods are needed.
5. Paste both into `tests/slack.properties.cfm`, copied from the committed
   `.template`.
6. Run `authTest()` to confirm.

### Documented gotcha

The bot must be a member of a channel before it can post there.
`chat.postMessage` to a channel the app has not joined returns `not_in_channel`
even with `chat:write` granted. Either `/invite @cfSlack` in the channel, or
rely on `chat:write.public`, which the manifest includes.

## 12. Examples

`examples/postMessage.cfm` is a runnable page covering configuration, a plain
message, a Block Kit message, a threaded reply, and error handling.

Alexander Kwaschny's `cf_dump` (MIT, https://github.com/kwaschny/cf_dump) is
vendored into `customtags/` with its LICENSE and an attribution README, and
registered in `examples/Application.cfc` via `this.customTagPaths`, resolved
with `getDirectoryFromPath( getCurrentTemplatePath() )`. Native `cfdump` does
not report data types, which is the entire point when verifying that a
timestamp came back as a string rather than a number.

Every `cf_dump` call in the examples passes the `blacklist` attribute naming the
credential keys, so tokens and secrets are suppressed in demo output:

```cfm
<cf_dump var="#slack.getMemento()#" blacklist="botToken,userToken,signingSecret,clientSecret">
```

This is defense in depth rather than the primary control. `getMemento()` already
masks secrets to their last four characters, so a blacklisted dump of a masked
struct fails safe even if one of the two mechanisms is later changed. The
examples are the pages most likely to get screen-shared or pasted into a
question, which is exactly where a live token should not appear.

Registering custom tags through `Application.cfc` rather than the ColdFusion
administrator means the configuration survives a CommandBox server rebuild.

## 13. Licensing

New work. `LICENSE` is MIT, copyright 2026 James Moberg (Sunstar Media). This
project's own code (`cfSlack.cfc`, tests, examples) is a clean-room
implementation with no third-party copyright. `customtags/` is the one
exception: it vendors Alexander Kwaschny's `cf_dump` tag (MIT license),
covered by its own `customtags/LICENSE` and `customtags/README.md`
attribution rather than the root `LICENSE`. The root `LICENSE` correctly
carries no third-party line, since it covers only this project's own code.

The README includes one acknowledgment line noting that an earlier unmaintained
library was consulted as a coverage reference. Courtesy, not obligation.

`box.json` is marked `"private": true`. No ForgeBox publication. Version 1.0.0.

## 14. Fresh repository push

`_source/` is gitignored and must never be committed. Verify before pushing:

```
git init
git add -A
git status                    # confirm _source/ and slack.properties.cfm are absent
git commit -m "Initial commit"
git branch -M main
git remote add origin https://github.com/JamoCA/cf-Slack.git
git push -u origin main
```

No history is carried over from any prior repository.

## 15. Implementation phases

1. Skeleton, configuration, `getMemento()` masking, token selection.
2. `sendHTTP()`, `callAPI()`, response contract, rate-limit surfacing.
3. Serialization seam, `boolToString()`, argument assembly.
4. `requestSpec.cfc` against phases 1 through 3.
5. The 50 wrapper methods plus `methodsSpec.cfc`.
6. Slack app creation, `liveSpec.cfc`, live verification.
7. Engine matrix runner and full seven-engine sweep.
8. README, examples, manifest, license, fresh push.
