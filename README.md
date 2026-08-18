# cfSlack

A ColdFusion component for the Slack Web API.

## Requirements

Adobe ColdFusion 2016 or later, or Lucee 5 or later.

The full 89-spec test suite (excluding the opt-in live suite) was run against
all seven target engines with `matrix/run-matrix.ps1`. Every engine reported
0 failures and 0 errors:

| Engine | Version tested |
|---|---|
| Adobe ColdFusion 2016 | 2016.0.17 |
| Adobe ColdFusion 2018 | 2018.0.19 |
| Adobe ColdFusion 2021 | 2021.0.23 |
| Adobe ColdFusion 2023 | 2023.0.23 |
| Adobe ColdFusion 2025 | 2025.0.12 |
| Lucee 5 | 5.4.8.2 |
| Lucee 6 | 6.2.8.20 |

BoxLang is not a supported target.

## Install

```
box install JamoCA/cf-Slack
```

Or clone the repository and drop `cfSlack.cfc` anywhere on your CFML mapping
path.

## Slack app setup

1. Go to https://api.slack.com/apps and choose Create New App, then From an
   app manifest.
2. Select the target workspace and paste the contents of
   `slack-app-manifest.yml`.
3. Install to Workspace and approve the scopes.
4. Copy the Bot User OAuth Token (`xoxb-`) and, if you need user-token
   methods, the User OAuth Token (`xoxp-`).
5. Copy the Signing Secret from Basic Information. It is accepted by the
   constructor and stored, but nothing in this version reads it; it is
   reserved for a future inbound-request project.
6. Create a test channel and invite the app to it with `/invite @cfSlack`
   (see the callout below for why this step matters).
7. If you plan to run the test suite against a live workspace, copy
   `tests/slack.properties.cfm.template` to `tests/slack.properties.cfm` and
   fill in the tokens and the test channel ID. That file is gitignored and is
   never committed.

## The bot must be invited to a channel

`chat.postMessage` returns `not_in_channel` the first time you post to a
channel the bot has not joined, even when the app holds the `chat:write`
scope. Slack requires bot presence in a channel before it can post there.

Two ways to fix it:

- Run `/invite @cfSlack` in the channel.
- Rely on the `chat:write.public` scope, which the manifest already
  requests. It lets the bot post to any public channel without being
  invited first, but it does not cover private channels.

This is a one-line fix once you know about it and an hour of confusion if
you do not.

## Quick start

```cfc
slack = new cfSlack(
	botToken = "xoxb-your-bot-token"
);

authResult = slack.authTest();
if ( !authResult.ok ) {
	writeOutput( "Auth failed: " & authResult.error );
	abort;
}

posted = slack.chatPostMessage(
	channel = "C0123456789",
	text    = "Hello from cfSlack"
);

if ( !posted.ok ) {
	writeOutput( "Post failed: " & posted.error );
}
```

## Response contract

Every method returns a struct. Nothing throws for an API-level failure; the
caller always checks `ok`.

| Condition | Returned struct |
|---|---|
| HTTP 200, valid JSON | Slack's deserialized response, verbatim. `ok` is Slack's own field. |
| HTTP 429 | `ok: false, error: "ratelimited", retryAfter: <seconds>, statusCode: 429` |
| HTTP 4xx or 5xx other than 429 | `ok: false, error: "http_error", statusCode: <n>, raw: <response body>` |
| Connection failure or timeout | `ok: false, error: "connection_failure", detail: <cfhttp status text>, statusCode: 0` |
| HTTP 200 with an unparseable or non-struct body | `ok: false, error: "invalid_response", statusCode: 200, raw: <response body>` |
| Required token not configured | `ok: false, error: "missing_bot_token"` or `ok: false, error: "missing_user_token"` |
| Invalid `tokenType` passed to `callAPI()` | `ok: false, error: "invalid_token_type"` |

A successful response is passed through untouched, so `response_metadata`,
`warning`, and every field api.slack.com documents for that endpoint arrive
exactly as Slack sent them.

## Rate limits

A 429 response comes back as `ok: false, error: "ratelimited"` with
`retryAfter` set from Slack's `Retry-After` header, in seconds.

There is no automatic retry. `chat.postMessage` is a Tier 1 method and Slack
can ask for waits of 30 seconds or more. Sleeping inside a web request thread
risks hanging the page load or tripping the CF request timeout, and it hides
the signal that the calling code is looping too aggressively. Decide in your
own code whether to sleep, queue, or give up.

## Block Kit

`blocks`, `attachments`, `view`, `metadata`, and `unfurls` accept either
form:

```cfc
// native CFML, serialized by the library
slack.chatPostMessage(
	channel = "C0123456789",
	text    = "Deploy finished",
	blocks  = [
		[ "type": "section", "text": [ "type": "mrkdwn", "text": "*Deploy* finished" ] ],
		[ "type": "context", "elements": [ [ "type": "mrkdwn", "text": "build 90210" ] ] ]
	]
);

// pre-built JSON string, sent verbatim
slack.chatPostMessage( channel = "C0123456789", text = "Deploy finished", blocks = jsonString );
```

A simple value (a string) is assumed to already be JSON and is sent as-is.
Anything else (an array or struct) goes through the library's own JSON
builder.

That builder emits numbers as strings. A struct value like `numMembers: 12`
is written as `"numMembers":"12"`, not `"numMembers":12`. If a payload needs
a real JSON number, either supply the `jsonUtil` option (below) or pass the
whole parameter as a pre-built JSON string.

### Booleans inside a complex parameter

A bare CFML `true` literal inside `blocks`, `attachments`, `view`,
`metadata`, or `unfurls` does not behave the same on every engine.

The Java class behind a bare `true` literal and behind `javacast(
"boolean", true )` was reflected on all seven target engines during the
engine matrix run:

| Engine | bare `true` literal | `javacast( "boolean", true )` |
|---|---|---|
| Adobe ColdFusion 2016 | `java.lang.String` | `java.lang.Boolean` |
| Adobe ColdFusion 2018 through 2025 | `coldfusion.runtime.CFBoolean` | `java.lang.Boolean` |
| Lucee 5 | `java.lang.Boolean` | `java.lang.Boolean` |
| Lucee 6 | `java.lang.Boolean` | `java.lang.Boolean` |

The library's JSON builder recognizes a real boolean only by its Java
class, so the class table above predicts which of two code paths a bare
`true` takes, but not, by itself, what either path actually puts on the
wire. That was measured directly, not inferred: a
`notToInclude( "YES" )` spec against `encodeComplex()` and `collect()`
passed on all seven engines (93 specs, 0 failures, 0 errors on every
engine), and the exact string was additionally confirmed with a direct
`javacast( "string", <value> )` probe on one engine per distinct class
(Adobe ColdFusion 2016 for `java.lang.String`, Adobe ColdFusion 2018 for
`coldfusion.runtime.CFBoolean`, Lucee 5 for `java.lang.Boolean`).

Measured result: `javacast( "string", value )` on a bare `true` literal
returns the four-character string `true` on every engine, on every class.
It is never `YES`, `TRUE`, `Yes`, or anything else. A bare boolean is not
corrupted by this code path on any supported engine.

What differs by engine is quoting, not content. `toJSON()` treats a value
as a real boolean only when its class is exactly `java.lang.Boolean`:

- On Lucee 5 and 6, a bare `true` literal already reflects as
  `java.lang.Boolean`, so it takes the real-boolean branch and is emitted
  as the unquoted JSON boolean `true`.
- On every Adobe version (2016 through 2025), a bare `true` literal
  reflects as `java.lang.String` (2016) or `coldfusion.runtime.CFBoolean`
  (2018 through 2025), neither of which is `java.lang.Boolean`, so it
  falls through to `encodeJSONString( javacast( "string", value ) )` and
  is emitted as the quoted JSON string `"true"`.

Identical calling code therefore produces two different, but both
well-formed and both truthy, wire payloads depending on engine: an
unquoted JSON boolean on Lucee, a quoted JSON string on Adobe. Neither is
Slack's expected type when a field's schema calls for a real boolean, and
neither is `YES`/`NO`.

The rule for callers: use `javacast( "boolean", x )` for a value that must
be a real JSON boolean inside a complex payload, or pass the whole parameter
as a pre-built JSON string. `javacast( "boolean", x )` reflects as
`java.lang.Boolean` on all seven engines, so it is universally safe.

Scalar parameters passed directly as method arguments (not inside `blocks`,
`attachments`, `view`, `metadata`, or `unfurls`) are not affected. Those go
through `boolToString()` and are always sent as the literal strings `"true"`
or `"false"`, regardless of engine.

## JSONUtil

By default, complex parameters are serialized by a small internal JSON
builder with no external dependency. If your application already has a
JSONUtil-style component available (for example, Nathan Mische's
`JSONUtil.cfc`, also known as cfjson, Apache License 2.0), you can supply it
instead:

```cfc
// nothing supplied - internal fallback builder
slack = new cfSlack( botToken = botToken );

// dot path - instantiated once inside init()
slack = new cfSlack( botToken = botToken, jsonUtil = "path.to.JSONUtil" );

// instance - injected and reused
slack = new cfSlack( botToken = botToken, jsonUtil = application.jsonUtil );
```

Either form is called as `jsonUtil.serializeJSON( var = value, strictMapping
= true )`, so a supplied component must accept those two named arguments.

The problem this avoids: Adobe ColdFusion's native `serializeJSON()`
converts numeric-looking strings into JSON numbers. A Block Kit text field
whose content is `"90210"` serializes to the bare number `90210` on Adobe
ColdFusion, which Slack can reject or misrender, while Lucee serializes the
same value correctly as a string. Native `serializeJSON()` is never called
on outbound request payloads, by either the internal builder or the
`strictMapping = true` path through JSONUtil.

## Pagination

`conversationsList`, `conversationsHistory`, `conversationsReplies`,
`conversationsMembers`, and `usersList` are cursor-paginated. Nothing in
this library auto-paginates; each call returns one page, and
`response_metadata.next_cursor` tells you whether there is another.

```cfc
allChannels = [];
cursor      = "";

while ( true ) {
	page = len( cursor )
		? slack.conversationsList( types = "public_channel", limit = 200, cursor = cursor )
		: slack.conversationsList( types = "public_channel", limit = 200 );

	if ( !page.ok ) {
		break;
	}

	for ( channelRecord in page.channels ) {
		arrayAppend( allChannels, channelRecord );
	}

	cursor = ( structKeyExists( page, "response_metadata" ) && structKeyExists( page.response_metadata, "next_cursor" ) )
		? page.response_metadata.next_cursor
		: "";

	if ( !len( cursor ) ) {
		break;
	}
}
```

The `cursor` argument is only passed on the second and later calls. Passing
an empty `cursor` explicitly on the first call would still transmit it as a
form field, since any argument the caller supplies is sent even when empty;
omitting it entirely lets Slack apply its own default (the first page).

## Method reference

50 wrapper methods. A method name is the Slack endpoint with the dots
removed and the following letter uppercased, so `chat.postMessage` becomes
`chatPostMessage` and `users.profile.get` becomes `usersProfileGet`.

"Bot" or "user" in the Token column names the token the method sends. "Bot
or user" means the method accepts a `useUserToken` argument (default
`false`) to switch to the user token. A method whose required token is not
configured returns `ok: false, error: "missing_bot_token"` or
`"missing_user_token"` without making a network call.

### chat (10)

| Method | Endpoint | Token |
|---|---|---|
| `chatPostMessage` | `chat.postMessage` | bot or user |
| `chatPostEphemeral` | `chat.postEphemeral` | bot |
| `chatUpdate` | `chat.update` | bot or user |
| `chatDelete` | `chat.delete` | bot or user |
| `chatMeMessage` | `chat.meMessage` | bot |
| `chatGetPermalink` | `chat.getPermalink` | bot |
| `chatScheduleMessage` | `chat.scheduleMessage` | bot |
| `chatDeleteScheduledMessage` | `chat.deleteScheduledMessage` | bot |
| `chatScheduledMessagesList` | `chat.scheduledMessages.list` | bot |
| `chatUnfurl` | `chat.unfurl` | bot |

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

`conversationsList` takes a `types` argument, for example
`public_channel,private_channel,mpim,im`. This one unified endpoint replaced
the separate `channels.*`, `groups.*`, `im.*`, and `mpim.*` families that
Slack has since retired.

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

| Method | Endpoint | Token |
|---|---|---|
| `viewsOpen` | `views.open` | bot |
| `viewsUpdate` | `views.update` | bot |
| `viewsPush` | `views.push` | bot |
| `viewsPublish` | `views.publish` | bot |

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

See the docblock on each method in `cfSlack.cfc` for its full argument list;
Slack's own snake_case names are used throughout (`thread_ts`,
`unfurl_links`, `link_names`), so whatever api.slack.com documents for a
parameter is what you type.

## Endpoints deliberately absent

| Endpoint family | Reason |
|---|---|
| `channels.*`, `groups.*`, `im.*`, `mpim.*` | Retired by Slack. Replaced by `conversations.*`. No aliases are provided; a familiar name that behaves subtly differently is worse than a missing one. |
| `dialog.open` | Superseded by `views.open` and Block Kit modals. |
| `rtm.*` | Replaced by Socket Mode, which needs a persistent WebSocket connection. CFML has no support for that, so this is not implementable, not merely deferred. |
| `apps.permissions.*` | Slack cancelled the Workspace Apps beta. The endpoints were removed. |
| `files.*` | `files.upload` is deprecated in favor of a three-step external upload flow that needs its own design. |
| `search.*`, `admin.*`, `usergroups.*` | Out of scope for this version. Reachable through `callAPI()`. |

## The `callAPI()` escape hatch

Every wrapper method is a thin call into `callAPI()`, and `callAPI()` is
public. Any Slack Web API endpoint this library does not wrap is still
reachable without forking the component:

```cfc
result = slack.callAPI(
	endpoint = "reactions.add",
	params   = [
		"channel":   "C0123456789",
		"timestamp": "1755394821.000300",
		"name":      "thumbsup"
	]
);

if ( !result.ok ) {
	writeOutput( "reactions.add failed: " & result.error );
}
```

`callAPI()` takes the endpoint name exactly as Slack documents it
(`reactions.add`, not a CFML-cased method name), a struct of parameters,
`tokenType` (`"bot"` or `"user"`, default `"bot"`), and `jsonParams`, an
array naming which of those parameter keys must be JSON-encoded rather than
sent as plain form fields. It returns the same response contract documented
above.

## Testing

The suite uses TestBox 4.x (pinned in `box.json`; TestBox 5 uses arrow
functions, which Adobe ColdFusion 2016 cannot parse).

`tests/runner.cfm` is a dev-only tool that will run any TestBox bundle under
any CFML mapping via `?directory=`; it is excluded from the packaged install
(see `box.json`'s `ignore` list) and must never be deployed to a publicly
reachable server.

Start the bundled server and hit the runner:

```
box server start
```

Then open `http://127.0.0.1:8580/tests/runner.cfm` in a browser, or fetch it
with `curl` for a JSON report:

```
curl "http://127.0.0.1:8580/tests/runner.cfm?reporter=json"
```

By default this runs `requestSpec.cfc`, `methodsSpec.cfc`, and `liveSpec.cfc`.
The live spec self-skips when `tests/slack.properties.cfm` is absent or its
tokens are blank, so a fresh clone stays green with zero Slack calls.

To enable the live suite against a real workspace, copy
`tests/slack.properties.cfm.template` to `tests/slack.properties.cfm` and
fill in a bot token and a test channel ID, per the Slack app setup steps
above.

To exclude the live suite explicitly (used by the engine matrix):

```
curl "http://127.0.0.1:8580/tests/runner.cfm?reporter=json&excludes=liveSpec"
```

To run the full seven-engine matrix:

```
pwsh -NoProfile -File matrix/run-matrix.ps1
```

This starts each engine as a throwaway CommandBox server, runs the suite
with the live spec excluded, tears the server down, and prints a results
table. Every engine needs to already be available to CommandBox (`box
server start cfengine=<name>` will download it on first use if not).

## License and acknowledgment

MIT. See `LICENSE`.

An earlier, unmaintained library (`coldfumonkeh/cfslack`, version 1.0.2,
2017) was read to build a coverage checklist during design, so this
component would not miss an endpoint a prior effort had already covered. No
code from it was carried over; this is a clean-room implementation built
against the current Slack Web API and current CFML engines.

`customtags/dump.cfm`, invoked in the examples as the `<cf_dump>` tag, is
vendored from Alexander Kwaschny's `cf_dump` (MIT license). Its own license
and attribution live in `customtags/LICENSE` and `customtags/README.md`.
