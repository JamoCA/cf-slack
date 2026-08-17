/**
* CFML client for the Slack Web API.
* https://api.slack.com/methods
*/
component output="false" hint="CFML client for the Slack Web API" {

	/**
	* Constructor
	* @botToken Bot user OAuth token (xoxb-). Required for bot-token methods.
	* @userToken User OAuth token (xoxp-). Required for user-token methods.
	* @signingSecret Reserved for inbound request verification. Unused in this version.
	* @clientID Reserved for OAuth. Unused in this version.
	* @clientSecret Reserved for OAuth. Unused in this version.
	* @jsonUtil Optional JSONUtil component path or instance for complex parameter serialization.
	* @baseURL Slack API base. A trailing slash is added if absent.
	* @timeout cfhttp timeout in seconds.
	* @userAgent User-Agent header sent with every request.
	*/
	public cfSlack function init(
		string  botToken      = "",
		string  userToken     = "",
		string  signingSecret = "",
		string  clientID      = "",
		string  clientSecret  = "",
		any     jsonUtil      = "",
		string  baseURL       = "https://slack.com/api/",
		numeric timeout       = 30,
		string  userAgent     = "cfSlack/1.0.0"
	) {
		variables.botToken      = trim( arguments.botToken );
		variables.userToken     = trim( arguments.userToken );
		variables.signingSecret = trim( arguments.signingSecret );
		variables.clientID      = trim( arguments.clientID );
		variables.clientSecret  = trim( arguments.clientSecret );
		variables.timeout       = arguments.timeout;
		variables.userAgent     = arguments.userAgent;

		variables.baseURL = trim( arguments.baseURL );
		if ( len( variables.baseURL ) && right( variables.baseURL, 1 ) neq "/" ) {
			variables.baseURL = variables.baseURL & "/";
		}

		variables.jsonUtil = "";
		if ( isObject( arguments.jsonUtil ) ) {
			variables.jsonUtil = arguments.jsonUtil;
		} else if ( isSimpleValue( arguments.jsonUtil ) && len( trim( arguments.jsonUtil ) ) ) {
			variables.jsonUtil = createObject( "component", trim( arguments.jsonUtil ) );
		}

		return this;
	}

	/**
	* Configuration as a struct, with every secret masked.
	*/
	public struct function getMemento() {
		return [
			"botToken":      maskSecret( variables.botToken ),
			"userToken":     maskSecret( variables.userToken ),
			"signingSecret": maskSecret( variables.signingSecret ),
			"clientID":      maskSecret( variables.clientID ),
			"clientSecret":  maskSecret( variables.clientSecret ),
			"baseURL":       variables.baseURL,
			"timeout":       variables.timeout,
			"userAgent":     variables.userAgent,
			"jsonUtil":      isObject( variables.jsonUtil ) ? getMetaData( variables.jsonUtil ).name : ""
		];
	}

	/**
	* Masks a secret. Empty stays empty; length 10 or less becomes all asterisks;
	* otherwise a recognized Slack token-type prefix (if any) is kept, followed by
	* "..." and the last four characters. No other plaintext is ever revealed.
	* @value The secret to mask
	*/
	private string function maskSecret( required string value ) {
		var total = len( arguments.value );
		if ( !total ) {
			return "";
		}
		if ( total lte 10 ) {
			return repeatString( "*", total );
		}

		var tokenPrefixes = [ "xoxb-", "xoxp-", "xoxa-", "xoxe-", "xoxs-", "xapp-" ];
		var prefix = "";
		for ( var candidate in tokenPrefixes ) {
			if ( left( arguments.value, len( candidate ) ) eq candidate ) {
				prefix = candidate;
				break;
			}
		}

		return prefix & "..." & right( arguments.value, 4 );
	}

	/**
	* Calls any Slack endpoint. Public escape hatch for methods this
	* component does not wrap.
	* @endpoint The Slack method name, for example chat.postMessage
	* @params Ordered struct of request parameters
	* @tokenType Which configured token to use: bot or user
	* @jsonParams Parameter keys whose values must be JSON encoded
	*/
	public struct function callAPI(
		required string endpoint,
		struct params     = [:],
		string tokenType  = "bot",
		array  jsonParams = []
	) {
		var auth = resolveToken( arguments.tokenType );
		if ( !auth.ok ) {
			return auth;
		}

		var fields = [:];
		for ( var key in arguments.params ) {
			var value = arguments.params[ key ];
			if ( arrayFindNoCase( arguments.jsonParams, key ) || !isSimpleValue( value ) ) {
				fields[ key ] = encodeComplex( value );
			} else {
				fields[ key ] = javacast( "string", value );
			}
		}

		// this.sendHTTP, not sendHTTP: an unscoped internal call to a method
		// using a named result= mis-scopes the capture on Adobe CF 2016.
		var httpResult = this.sendHTTP(
			endpointURL = variables.baseURL & arguments.endpoint,
			token       = auth.token,
			formFields  = fields
		);

		return normalizeResponse( httpResult );
	}

	/**
	* Issues the HTTP request. Public so specs can mock the transport.
	* Returns the raw cfhttp result struct.
	* @endpointURL Fully qualified Slack endpoint URL
	* @token The bearer token to send
	* @formFields Ordered struct of form fields
	*/
	public struct function sendHTTP(
		required string endpointURL,
		required string token,
		required struct formFields
	) {
		var httpResult = [:];
		var headers    = resolveOutgoingHeaders( arguments.token, arguments.formFields );

		cfhttp(
			method       = "POST",
			url          = arguments.endpointURL,
			charset      = "utf-8",
			getAsBinary  = "never",
			timeout      = variables.timeout,
			throwOnError = false,
			result       = "httpResult"
		) {
			for ( var headerName in headers ) {
				cfhttpparam( type = "header", name = headerName, value = headers[ headerName ] );
			}

			for ( var key in arguments.formFields ) {
				cfhttpparam( type = "formfield", name = key, value = arguments.formFields[ key ] );
			}
		}

		return httpResult;
	}

	/**
	* Builds the header set actually sent on the wire for one request: the
	* standard three headers from buildRequestHeaders(), plus a Content-Type
	* header when there are no form fields.
	*
	* cfhttp adds Content-Type: application/x-www-form-urlencoded on its own
	* whenever at least one formfield param is present, but some HTTP stacks
	* omit the header entirely rather than sending it with an empty body,
	* and Slack has historically been picky about that on some endpoints
	* (authTest, usersIdentity, dndEndSnooze, dndEndDnd, teamInfo,
	* teamProfileGet, emojiList, and conversationsList can all be called
	* with zero form fields). Kept out of buildRequestHeaders() so that
	* helper's contract (exactly three headers) stays exactly what the
	* existing header specs assert, and the header is added here rather
	* than unconditionally so it is never sent twice.
	* @token The bearer token to send in the Authorization header
	* @formFields The form fields that will be sent with the request
	*/
	private struct function resolveOutgoingHeaders( required string token, required struct formFields ) {
		var headers = buildRequestHeaders( arguments.token );
		if ( !structCount( arguments.formFields ) ) {
			headers[ "Content-Type" ] = "application/x-www-form-urlencoded";
		}
		return headers;
	}

	/**
	* Builds the request headers sent with every Slack API call.
	* @token The bearer token to send in the Authorization header
	*/
	private struct function buildRequestHeaders( required string token ) {
		return [
			"Authorization": "Bearer " & arguments.token,
			"User-Agent":    variables.userAgent,
			"Accept":        "application/json"
		];
	}

	/**
	* Converts a raw cfhttp result into the documented response contract.
	* @httpResult The struct returned by sendHTTP
	*/
	private struct function normalizeResponse( required struct httpResult ) {
		var status = getHTTPStatus( arguments.httpResult );
		var body   = "";

		if ( structKeyExists( arguments.httpResult, "fileContent" ) ) {
			body = isSimpleValue( arguments.httpResult.fileContent )
				? arguments.httpResult.fileContent
				: toString( arguments.httpResult.fileContent );
		}

		if ( !status ) {
			return [
				"ok":         false,
				"error":      "connection_failure",
				"detail":     structKeyExists( arguments.httpResult, "statusCode" ) ? arguments.httpResult.statusCode : "unknown",
				"statusCode": 0
			];
		}

		if ( status eq 429 ) {
			return [
				"ok":         false,
				"error":      "ratelimited",
				"retryAfter": getRetryAfter( arguments.httpResult ),
				"statusCode": 429
			];
		}

		if ( status neq 200 ) {
			return [
				"ok":         false,
				"error":      "http_error",
				"statusCode": status,
				"raw":        body
			];
		}

		if ( !isJSON( body ) ) {
			return [ "ok": false, "error": "invalid_response", "statusCode": 200, "raw": body ];
		}

		var parsed = deserializeJSON( body );
		if ( !isStruct( parsed ) || !structKeyExists( parsed, "ok" ) ) {
			return [ "ok": false, "error": "invalid_response", "statusCode": 200, "raw": body ];
		}

		return parsed;
	}

	/**
	* Extracts the numeric HTTP status. Returns 0 for a connection failure.
	* @httpResult The struct returned by sendHTTP
	*/
	private numeric function getHTTPStatus( required struct httpResult ) {
		if ( structKeyExists( arguments.httpResult, "status_code" ) && isNumeric( arguments.httpResult.status_code ) ) {
			return javacast( "int", arguments.httpResult.status_code );
		}
		if ( structKeyExists( arguments.httpResult, "statusCode" ) ) {
			var digits = reReplace( arguments.httpResult.statusCode, "[^0-9]", "", "all" );
			if ( len( digits ) gte 3 ) {
				return javacast( "int", left( digits, 3 ) );
			}
		}
		return javacast( "int", 0 );
	}

	/**
	* Reads the Retry-After response header. Defaults to 60 when absent.
	* @httpResult The struct returned by sendHTTP
	*/
	private numeric function getRetryAfter( required struct httpResult ) {
		if ( !structKeyExists( arguments.httpResult, "responseHeader" ) ) {
			return javacast( "int", 60 );
		}
		var headers = arguments.httpResult.responseHeader;
		if ( !structKeyExists( headers, "Retry-After" ) ) {
			return javacast( "int", 60 );
		}

		var value = headers[ "Retry-After" ];
		if ( !isSimpleValue( value ) && isArray( value ) && arrayLen( value ) ) {
			value = value[ 1 ];
		}
		return isNumeric( value ) ? javacast( "int", value ) : javacast( "int", 60 );
	}

	/**
	* Selects and validates the configured token for a request, returning a
	* structured failure result if the tokenType is invalid or the token is missing.
	* @tokenType Must be bot or user. Any other value returns ok: false with
	* error: invalid_token_type, without making any network call.
	*/
	private struct function resolveToken( required string tokenType ) {
		var isUser = ( arguments.tokenType eq "user" );
		var isBot  = ( arguments.tokenType eq "bot" );

		if ( !isBot && !isUser ) {
			return [ "ok": false, "error": "invalid_token_type" ];
		}

		var token = isUser ? variables.userToken : variables.botToken;

		if ( !len( token ) ) {
			return [
				"ok":    false,
				"error": isUser ? "missing_user_token" : "missing_bot_token"
			];
		}
		return [ "ok": true, "token": token ];
	}

	/**
	* Converts a boolean to the literal string Slack expects.
	* @value The boolean to convert
	*/
	private string function boolToString( required boolean value ) {
		return arguments.value ? "true" : "false";
	}

	/**
	* Builds an ordered parameter struct from a method's arguments scope,
	* omitting anything the caller did not supply.
	* If a key appears in both booleanKeys and jsonKeys, booleanKeys wins,
	* because it is checked first. No wrapper method lists a key in both
	* today, so this is currently theoretical, but it is the resolution
	* order if one ever does.
	* A key that belongs in booleanKeys but is left out of it (method 51,
	* say, forgets to list a new boolean parameter) is not rejected: the
	* value is a CFML simple value, so it falls through to the
	* isSimpleValue() branch and is sent as javacast( "string", value ) -
	* the identical expression toJSON() falls back to for a bare boolean
	* inside a complex payload. Measured directly on all seven target
	* engines (Adobe ColdFusion 2016 through 2025, Lucee 5, Lucee 6): that
	* expression always returns the four-character string "true" or
	* "false", never "YES"/"NO". A forgotten boolean key therefore still
	* reaches Slack as a working "true"/"false" form field, not YES/NO or
	* anything else Slack would obviously reject. The one place the
	* omission actually costs something is inside a JSON-encoded complex
	* payload (blocks, attachments, view, metadata, unfurls) whose schema
	* calls for a real JSON boolean: there, the same expression is what
	* toJSON() emits, quoted, as "true" instead of the unquoted boolean
	* true on Adobe, so a strict-schema field can reject the quoted form.
	* See the README's Booleans section for the full measurement. Naming
	* the key in booleanKeys (for a form field) or jsonKeys with a real
	* javacast( "boolean", x ) value (for a complex payload) is still the
	* documented, deliberate path and should always be used regardless.
	* @args The calling method's arguments scope
	* @keys Ordered comma list of every parameter the endpoint accepts
	* @booleanKeys Comma list of keys requiring boolean conversion
	* @jsonKeys Comma list of keys requiring JSON encoding
	*/
	private struct function collect(
		required struct args,
		required string keys,
		string booleanKeys = "",
		string jsonKeys    = ""
	) {
		var params = [:];

		for ( var key in listToArray( arguments.keys ) ) {
			if ( !structKeyExists( arguments.args, key ) ) {
				continue;
			}
			var value = arguments.args[ key ];

			if ( listFindNoCase( arguments.booleanKeys, key ) ) {
				params[ key ] = boolToString( value );
			} else if ( listFindNoCase( arguments.jsonKeys, key ) ) {
				params[ key ] = encodeComplex( value );
			} else if ( isSimpleValue( value ) ) {
				params[ key ] = javacast( "string", value );
			} else {
				params[ key ] = encodeComplex( value );
			}
		}

		return params;
	}

	/**
	* Serializes a complex parameter value for transmission as a form field.
	* A simple value is assumed to be JSON already and is returned verbatim.
	* @value The value to encode
	*/
	private string function encodeComplex( required any value ) {
		if ( isSimpleValue( arguments.value ) ) {
			return arguments.value;
		}
		if ( isObject( variables.jsonUtil ) ) {
			// Confirmed against the real JSONUtil.cfc (Nathan Mische / cfjson,
			// Apache License 2.0, found in the global CustomTags directory
			// c:\CFusionExtra\customtags\JSONUtil.cfc; not vendored in this
			// repository): serializeJSON( var, serializeQueryByColumns = false,
			// strictMapping = false ). There is no stringNumbers argument.
			// strictMapping = false reproduces the same numeric-string coercion
			// bug as native serializeJSON() (verified: {"zip":"94103"} becomes
			// {"zip":94103.0}); strictMapping = true preserves the string,
			// because it dispatches on the value's underlying Java class
			// (java.lang.String) before falling through to the isNumeric() check.
			return variables.jsonUtil.serializeJSON( var = arguments.value, strictMapping = true );
		}
		return toJSON( arguments.value );
	}

	/**
	* Internal JSON builder. Every scalar is quoted except a real boolean,
	* meaning specifically a value produced with javacast( "boolean", ... ),
	* because CFML cannot distinguish the string "90210" from the number
	* 90210 and Adobe ColdFusion's serializeJSON coerces the former.
	* @value The value to encode
	*/
	private string function toJSON( required any value ) {
		if ( isArray( arguments.value ) ) {
			var items = [];
			for ( var item in arguments.value ) {
				arrayAppend( items, toJSON( item ) );
			}
			return "[" & arrayToList( items, "," ) & "]";
		}

		if ( isStruct( arguments.value ) ) {
			var pairs = [];
			for ( var key in arguments.value ) {
				arrayAppend( pairs, encodeJSONString( key ) & ":" & toJSON( arguments.value[ key ] ) );
			}
			return "{" & arrayToList( pairs, "," ) & "}";
		}

		// isBoolean()/isNumeric() cannot be used here: isBoolean() returns true
		// for the STRINGS "yes", "no", "true", and "false" too, so a Block Kit
		// text field whose literal content is the word "yes" would otherwise be
		// emitted as an unquoted JSON true. Verified on ACF 2016.0.17: the
		// underlying Java class reliably tells a real boolean apart from a
		// boolean-looking string. javacast( "boolean", ... ) reflects as
		// java.lang.Boolean; every CFML string, including "yes"/"true"/"no"/
		// "false", reflects as java.lang.String. A bare CFML boolean literal or
		// expression result (not javacast) ALSO reflects as java.lang.String on
		// ACF2016, so it is quoted here rather than emitted as a JSON boolean;
		// this codebase's own style already requires javacast( "boolean", ... )
		// for any boolean value headed to JSON, so real booleans built that way
		// are still emitted unquoted. A payload that needs a JSON boolean some
		// other way must supply jsonUtil or pass a pre-built JSON string.
		if ( arguments.value.getClass().getName() eq "java.lang.Boolean" ) {
			return boolToString( arguments.value );
		}

		return encodeJSONString( javacast( "string", arguments.value ) );
	}

	/**
	* Sends a message to a channel.
	* https://api.slack.com/methods/chat.postMessage
	* @channel Channel, private group, or user ID to send to
	* @text Message text. Used as the notification fallback when blocks are supplied.
	* @blocks Block Kit array, or a pre-built JSON string
	* @attachments Legacy attachments. Prefer blocks.
	* @metadata Message metadata struct, or a pre-built JSON string
	* @thread_ts Parent message ts, to reply in a thread
	* @reply_broadcast Also send the threaded reply to the channel
	* @link_names Link channel names and usernames
	* @unfurl_links Enable unfurling of text-based content
	* @unfurl_media Enable unfurling of media content
	* @mrkdwn Disable to send the text as plain text
	* @parse Change how messages are treated
	* @username Override the bot name. Requires the chat:write.customize scope.
	* @icon_url Override the bot icon. Requires the chat:write.customize scope.
	* @icon_emoji Override the bot icon. Requires the chat:write.customize scope.
	* @useUserToken Send as the authed user instead of the bot
	*/
	public struct function chatPostMessage(
		required string channel,
		string  text,
		any     blocks,
		any     attachments,
		any     metadata,
		string  thread_ts,
		boolean reply_broadcast,
		boolean link_names,
		boolean unfurl_links,
		boolean unfurl_media,
		boolean mrkdwn,
		string  parse,
		string  username,
		string  icon_url,
		string  icon_emoji,
		boolean useUserToken = false
	) {
		return callAPI(
			endpoint  = "chat.postMessage",
			params    = collect(
				args        = arguments,
				keys        = "channel,text,blocks,attachments,metadata,thread_ts,reply_broadcast,link_names,unfurl_links,unfurl_media,mrkdwn,parse,username,icon_url,icon_emoji",
				booleanKeys = "reply_broadcast,link_names,unfurl_links,unfurl_media,mrkdwn",
				jsonKeys    = "blocks,attachments,metadata"
			),
			tokenType = arguments.useUserToken ? "user" : "bot"
		);
	}

	/**
	* Updates a message.
	* https://api.slack.com/methods/chat.update
	* @channel Channel containing the message
	* @ts Timestamp of the message to update
	* @text Replacement text
	* @blocks Replacement Block Kit array, or a pre-built JSON string
	* @attachments Legacy attachments. Prefer blocks.
	* @metadata Message metadata struct, or a pre-built JSON string
	* @link_names Link channel names and usernames
	* @parse Change how messages are treated
	* @reply_broadcast Broadcast a threaded reply to the channel
	* @useUserToken Update as the authed user instead of the bot
	*/
	public struct function chatUpdate(
		required string channel,
		required string ts,
		string  text,
		any     blocks,
		any     attachments,
		any     metadata,
		boolean link_names,
		string  parse,
		boolean reply_broadcast,
		boolean useUserToken = false
	) {
		return callAPI(
			endpoint  = "chat.update",
			params    = collect(
				args        = arguments,
				keys        = "channel,ts,text,blocks,attachments,metadata,link_names,parse,reply_broadcast",
				booleanKeys = "link_names,reply_broadcast",
				jsonKeys    = "blocks,attachments,metadata"
			),
			tokenType = arguments.useUserToken ? "user" : "bot"
		);
	}

	/**
	* Sends an ephemeral message visible only to one user in a channel.
	* https://api.slack.com/methods/chat.postEphemeral
	* @channel Channel, private group, or IM channel to send to
	* @user User ID of the user who will see the message
	* @text Message text. Used as the notification fallback when blocks are supplied.
	* @blocks Block Kit array, or a pre-built JSON string
	* @attachments Legacy attachments. Prefer blocks.
	* @thread_ts Parent message ts, to reply in a thread
	* @link_names Link channel names and usernames
	* @parse Change how messages are treated
	* @username Override the bot name. Requires the chat:write.customize scope.
	* @icon_url Override the bot icon. Requires the chat:write.customize scope.
	* @icon_emoji Override the bot icon. Requires the chat:write.customize scope.
	*/
	public struct function chatPostEphemeral(
		required string channel,
		required string user,
		string  text,
		any     blocks,
		any     attachments,
		string  thread_ts,
		boolean link_names,
		string  parse,
		string  username,
		string  icon_url,
		string  icon_emoji
	) {
		return callAPI(
			endpoint  = "chat.postEphemeral",
			params    = collect(
				args        = arguments,
				keys        = "channel,user,text,blocks,attachments,thread_ts,link_names,parse,username,icon_url,icon_emoji",
				booleanKeys = "link_names",
				jsonKeys    = "blocks,attachments"
			),
			tokenType = "bot"
		);
	}

	/**
	* Deletes a message.
	* https://api.slack.com/methods/chat.delete
	* @channel Channel containing the message
	* @ts Timestamp of the message to delete
	* @useUserToken Delete as the authed user instead of the bot
	*/
	public struct function chatDelete(
		required string channel,
		required string ts,
		boolean useUserToken = false
	) {
		return callAPI(
			endpoint  = "chat.delete",
			params    = collect(
				args = arguments,
				keys = "channel,ts"
			),
			tokenType = arguments.useUserToken ? "user" : "bot"
		);
	}

	/**
	* Sends a me-style message, displayed as an italicized action.
	* https://api.slack.com/methods/chat.meMessage
	* @channel Channel, private group, or IM channel to send to
	* @text Message text
	*/
	public struct function chatMeMessage(
		required string channel,
		required string text
	) {
		return callAPI(
			endpoint  = "chat.meMessage",
			params    = collect(
				args = arguments,
				keys = "channel,text"
			),
			tokenType = "bot"
		);
	}

	/**
	* Retrieves a permalink URL for a message.
	* https://api.slack.com/methods/chat.getPermalink
	* @channel Channel containing the message
	* @message_ts Timestamp of the message to link to
	*/
	public struct function chatGetPermalink(
		required string channel,
		required string message_ts
	) {
		return callAPI(
			endpoint  = "chat.getPermalink",
			params    = collect(
				args = arguments,
				keys = "channel,message_ts"
			),
			tokenType = "bot"
		);
	}

	/**
	* Schedules a message to be sent in the future.
	* https://api.slack.com/methods/chat.scheduleMessage
	* @channel Channel, private group, or IM channel to send to
	* @post_at Unix timestamp of when the message should be sent
	* @text Message text. Used as the notification fallback when blocks are supplied.
	* @blocks Block Kit array, or a pre-built JSON string
	* @attachments Legacy attachments. Prefer blocks.
	* @metadata Message metadata struct, or a pre-built JSON string
	* @thread_ts Parent message ts, to reply in a thread
	* @reply_broadcast Also send the threaded reply to the channel
	* @link_names Link channel names and usernames
	* @unfurl_links Enable unfurling of text-based content
	* @unfurl_media Enable unfurling of media content
	* @parse Change how messages are treated
	*/
	public struct function chatScheduleMessage(
		required string channel,
		required string post_at,
		string  text,
		any     blocks,
		any     attachments,
		any     metadata,
		string  thread_ts,
		boolean reply_broadcast,
		boolean link_names,
		boolean unfurl_links,
		boolean unfurl_media,
		string  parse
	) {
		return callAPI(
			endpoint  = "chat.scheduleMessage",
			params    = collect(
				args        = arguments,
				keys        = "channel,post_at,text,blocks,attachments,metadata,thread_ts,reply_broadcast,link_names,unfurl_links,unfurl_media,parse",
				booleanKeys = "reply_broadcast,link_names,unfurl_links,unfurl_media",
				jsonKeys    = "blocks,attachments,metadata"
			),
			tokenType = "bot"
		);
	}

	/**
	* Deletes a pending scheduled message before it is sent.
	* https://api.slack.com/methods/chat.deleteScheduledMessage
	* @channel Channel the scheduled message was set to post to
	* @scheduled_message_id ID of the scheduled message to delete
	*/
	public struct function chatDeleteScheduledMessage(
		required string channel,
		required string scheduled_message_id
	) {
		return callAPI(
			endpoint  = "chat.deleteScheduledMessage",
			params    = collect(
				args = arguments,
				keys = "channel,scheduled_message_id"
			),
			tokenType = "bot"
		);
	}

	/**
	* Lists all pending scheduled messages.
	* https://api.slack.com/methods/chat.scheduledMessages.list
	* @channel Channel to filter results by
	* @cursor Pagination cursor from a previous response's response_metadata
	* @limit Maximum number of scheduled messages to return
	* @latest Latest Unix timestamp to include in results
	* @oldest Oldest Unix timestamp to include in results
	* @team_id Encoded team ID, required if the token is workspace-scoped
	*/
	public struct function chatScheduledMessagesList(
		string  channel,
		string  cursor,
		numeric limit,
		string  latest,
		string  oldest,
		string  team_id
	) {
		return callAPI(
			endpoint  = "chat.scheduledMessages.list",
			params    = collect(
				args = arguments,
				keys = "channel,cursor,limit,latest,oldest,team_id"
			),
			tokenType = "bot"
		);
	}

	/**
	* Provides custom unfurl behavior for a message's links.
	* https://api.slack.com/methods/chat.unfurl
	* @channel Channel containing the message
	* @ts Timestamp of the message to unfurl
	* @unfurls Struct mapping each URL to its unfurl attachment, or a pre-built JSON string
	* @user_auth_required Prompt the user to authenticate before unfurling
	* @user_auth_message Message to display alongside the user auth prompt
	* @user_auth_url URL to send the user to for authentication
	*/
	public struct function chatUnfurl(
		required string channel,
		required string ts,
		any     unfurls,
		boolean user_auth_required,
		string  user_auth_message,
		string  user_auth_url
	) {
		return callAPI(
			endpoint  = "chat.unfurl",
			params    = collect(
				args        = arguments,
				keys        = "channel,ts,unfurls,user_auth_required,user_auth_message,user_auth_url",
				booleanKeys = "user_auth_required",
				jsonKeys    = "unfurls"
			),
			tokenType = "bot"
		);
	}

	/**
	* Archives a conversation.
	* https://api.slack.com/methods/conversations.archive
	* @channel ID of the conversation to archive
	*/
	public struct function conversationsArchive( required string channel ) {
		return callAPI(
			endpoint  = "conversations.archive",
			params    = collect(
				args = arguments,
				keys = "channel"
			),
			tokenType = "bot"
		);
	}

	/**
	* Closes a direct message or multi-person direct message.
	* https://api.slack.com/methods/conversations.close
	* @channel ID of the conversation to close
	*/
	public struct function conversationsClose( required string channel ) {
		return callAPI(
			endpoint  = "conversations.close",
			params    = collect(
				args = arguments,
				keys = "channel"
			),
			tokenType = "bot"
		);
	}

	/**
	* Initiates a public or private channel-based conversation.
	* https://api.slack.com/methods/conversations.create
	* @name Name of the channel to create
	* @is_private Create a private channel instead of a public one
	* @team_id Encoded team ID, required if the token is workspace-scoped
	*/
	public struct function conversationsCreate(
		required string name,
		boolean is_private,
		string  team_id
	) {
		return callAPI(
			endpoint  = "conversations.create",
			params    = collect(
				args        = arguments,
				keys        = "name,is_private,team_id",
				booleanKeys = "is_private"
			),
			tokenType = "bot"
		);
	}

	/**
	* Fetches a conversation's history of messages and events.
	* https://api.slack.com/methods/conversations.history
	* @channel ID of the conversation to fetch history for
	* @cursor Pagination cursor from a previous response's response_metadata
	* @limit Maximum number of items to return
	* @latest End of the time range of messages to include
	* @oldest Start of the time range of messages to include
	* @inclusive Include messages with latest or oldest timestamps in results
	* @include_all_metadata Return all message metadata when constructing responses
	*/
	public struct function conversationsHistory(
		required string channel,
		string  cursor,
		numeric limit,
		string  latest,
		string  oldest,
		boolean inclusive,
		boolean include_all_metadata
	) {
		return callAPI(
			endpoint  = "conversations.history",
			params    = collect(
				args        = arguments,
				keys        = "channel,cursor,limit,latest,oldest,inclusive,include_all_metadata",
				booleanKeys = "inclusive,include_all_metadata"
			),
			tokenType = "bot"
		);
	}

	/**
	* Retrieves information about a conversation.
	* https://api.slack.com/methods/conversations.info
	* @channel ID of the conversation to fetch information for
	* @include_locale Include the locale for the conversation
	* @include_num_members Include the member count for the conversation
	*/
	public struct function conversationsInfo(
		required string channel,
		boolean include_locale,
		boolean include_num_members
	) {
		return callAPI(
			endpoint  = "conversations.info",
			params    = collect(
				args        = arguments,
				keys        = "channel,include_locale,include_num_members",
				booleanKeys = "include_locale,include_num_members"
			),
			tokenType = "bot"
		);
	}

	/**
	* Invites users to a channel.
	* https://api.slack.com/methods/conversations.invite
	* @channel ID of the conversation to invite users to
	* @users Comma-separated list of user IDs to invite
	* @force Continue inviting valid users even if some invites fail
	*/
	public struct function conversationsInvite(
		required string channel,
		required string users,
		boolean force
	) {
		return callAPI(
			endpoint  = "conversations.invite",
			params    = collect(
				args        = arguments,
				keys        = "channel,users,force",
				booleanKeys = "force"
			),
			tokenType = "bot"
		);
	}

	/**
	* Joins an existing conversation.
	* https://api.slack.com/methods/conversations.join
	* @channel ID of the conversation to join
	*/
	public struct function conversationsJoin( required string channel ) {
		return callAPI(
			endpoint  = "conversations.join",
			params    = collect(
				args = arguments,
				keys = "channel"
			),
			tokenType = "bot"
		);
	}

	/**
	* Removes a user from a conversation.
	* https://api.slack.com/methods/conversations.kick
	* @channel ID of the conversation to remove the user from
	* @user ID of the user to remove
	*/
	public struct function conversationsKick(
		required string channel,
		required string user
	) {
		return callAPI(
			endpoint  = "conversations.kick",
			params    = collect(
				args = arguments,
				keys = "channel,user"
			),
			tokenType = "bot"
		);
	}

	/**
	* Leaves a conversation.
	* https://api.slack.com/methods/conversations.leave
	* @channel ID of the conversation to leave
	*/
	public struct function conversationsLeave( required string channel ) {
		return callAPI(
			endpoint  = "conversations.leave",
			params    = collect(
				args = arguments,
				keys = "channel"
			),
			tokenType = "bot"
		);
	}

	/**
	* Lists all conversations in a workspace.
	* https://api.slack.com/methods/conversations.list
	* @cursor Pagination cursor from a previous response's response_metadata
	* @limit Maximum number of items to return
	* @types Comma-separated list of conversation types to include: public_channel, private_channel, mpim, im
	* @exclude_archived Exclude archived conversations from the list
	* @team_id Encoded team ID, required if the token is workspace-scoped
	*/
	public struct function conversationsList(
		string  cursor,
		numeric limit,
		string  types,
		boolean exclude_archived,
		string  team_id
	) {
		return callAPI(
			endpoint  = "conversations.list",
			params    = collect(
				args        = arguments,
				keys        = "cursor,limit,types,exclude_archived,team_id",
				booleanKeys = "exclude_archived"
			),
			tokenType = "bot"
		);
	}

	/**
	* Sets the read cursor in a conversation.
	* https://api.slack.com/methods/conversations.mark
	* @channel ID of the conversation to set the read cursor for
	* @ts Timestamp to mark the read cursor at
	*/
	public struct function conversationsMark(
		required string channel,
		required string ts
	) {
		return callAPI(
			endpoint  = "conversations.mark",
			params    = collect(
				args = arguments,
				keys = "channel,ts"
			),
			tokenType = "bot"
		);
	}

	/**
	* Retrieves members of a conversation.
	* https://api.slack.com/methods/conversations.members
	* @channel ID of the conversation to list members of
	* @cursor Pagination cursor from a previous response's response_metadata
	* @limit Maximum number of items to return
	*/
	public struct function conversationsMembers(
		required string channel,
		string  cursor,
		numeric limit
	) {
		return callAPI(
			endpoint  = "conversations.members",
			params    = collect(
				args = arguments,
				keys = "channel,cursor,limit"
			),
			tokenType = "bot"
		);
	}

	/**
	* Opens or resumes a direct or multi-person direct message.
	* https://api.slack.com/methods/conversations.open
	* @channel Resume a conversation by supplying an im or mpim ID
	* @users Comma-separated list of user IDs, up to 8, to open or resume a conversation with
	* @return_im Do not create a direct message conversation if it does not already exist
	* @prevent_creation Do not create a conversation if it does not already exist
	*/
	public struct function conversationsOpen(
		string  channel,
		string  users,
		boolean return_im,
		boolean prevent_creation
	) {
		return callAPI(
			endpoint  = "conversations.open",
			params    = collect(
				args        = arguments,
				keys        = "channel,users,return_im,prevent_creation",
				booleanKeys = "return_im,prevent_creation"
			),
			tokenType = "bot"
		);
	}

	/**
	* Renames a conversation.
	* https://api.slack.com/methods/conversations.rename
	* @channel ID of the conversation to rename
	* @name New name for the conversation
	*/
	public struct function conversationsRename(
		required string channel,
		required string name
	) {
		return callAPI(
			endpoint  = "conversations.rename",
			params    = collect(
				args = arguments,
				keys = "channel,name"
			),
			tokenType = "bot"
		);
	}

	/**
	* Retrieves a thread of messages posted to a conversation.
	* https://api.slack.com/methods/conversations.replies
	* @channel ID of the conversation containing the thread
	* @ts Timestamp of either the parent message or a reply in the thread
	* @cursor Pagination cursor from a previous response's response_metadata
	* @limit Maximum number of items to return
	* @latest End of the time range of messages to include
	* @oldest Start of the time range of messages to include
	* @inclusive Include messages with latest or oldest timestamps in results
	* @include_all_metadata Return all message metadata when constructing responses
	*/
	public struct function conversationsReplies(
		required string channel,
		required string ts,
		string  cursor,
		numeric limit,
		string  latest,
		string  oldest,
		boolean inclusive,
		boolean include_all_metadata
	) {
		return callAPI(
			endpoint  = "conversations.replies",
			params    = collect(
				args        = arguments,
				keys        = "channel,ts,cursor,limit,latest,oldest,inclusive,include_all_metadata",
				booleanKeys = "inclusive,include_all_metadata"
			),
			tokenType = "bot"
		);
	}

	/**
	* Sets the purpose for a conversation.
	* https://api.slack.com/methods/conversations.setPurpose
	* @channel ID of the conversation to set the purpose for
	* @purpose New purpose text
	*/
	public struct function conversationsSetPurpose(
		required string channel,
		required string purpose
	) {
		return callAPI(
			endpoint  = "conversations.setPurpose",
			params    = collect(
				args = arguments,
				keys = "channel,purpose"
			),
			tokenType = "bot"
		);
	}

	/**
	* Sets the topic for a conversation.
	* https://api.slack.com/methods/conversations.setTopic
	* @channel ID of the conversation to set the topic for
	* @topic New topic text
	*/
	public struct function conversationsSetTopic(
		required string channel,
		required string topic
	) {
		return callAPI(
			endpoint  = "conversations.setTopic",
			params    = collect(
				args = arguments,
				keys = "channel,topic"
			),
			tokenType = "bot"
		);
	}

	/**
	* Reverses conversation archival.
	* https://api.slack.com/methods/conversations.unarchive
	* @channel ID of the conversation to unarchive
	*/
	public struct function conversationsUnarchive( required string channel ) {
		return callAPI(
			endpoint  = "conversations.unarchive",
			params    = collect(
				args = arguments,
				keys = "channel"
			),
			tokenType = "bot"
		);
	}

	/**
	* Retrieves information about a user.
	* https://api.slack.com/methods/users.info
	* @user ID of the user to fetch information for
	* @include_locale Include the locale for the user
	*/
	public struct function usersInfo(
		required string user,
		boolean include_locale
	) {
		return callAPI(
			endpoint  = "users.info",
			params    = collect(
				args        = arguments,
				keys        = "user,include_locale",
				booleanKeys = "include_locale"
			),
			tokenType = "bot"
		);
	}

	/**
	* Lists all users in a workspace.
	* https://api.slack.com/methods/users.list
	* @cursor Pagination cursor from a previous response's response_metadata
	* @limit Maximum number of items to return
	* @include_locale Include the locale for each user
	* @team_id Encoded team ID, required if the token is workspace-scoped
	*/
	public struct function usersList(
		string  cursor,
		numeric limit,
		boolean include_locale,
		string  team_id
	) {
		return callAPI(
			endpoint  = "users.list",
			params    = collect(
				args        = arguments,
				keys        = "cursor,limit,include_locale,team_id",
				booleanKeys = "include_locale"
			),
			tokenType = "bot"
		);
	}

	/**
	* Finds a user by looking up their registered email address.
	* https://api.slack.com/methods/users.lookupByEmail
	* @email Email address to look up
	*/
	public struct function usersLookupByEmail( required string email ) {
		return callAPI(
			endpoint  = "users.lookupByEmail",
			params    = collect(
				args = arguments,
				keys = "email"
			),
			tokenType = "bot"
		);
	}

	/**
	* Retrieves a user's current presence.
	* https://api.slack.com/methods/users.getPresence
	* @user ID of the user to fetch presence for
	*/
	public struct function usersGetPresence( string user ) {
		return callAPI(
			endpoint  = "users.getPresence",
			params    = collect(
				args = arguments,
				keys = "user"
			),
			tokenType = "bot"
		);
	}

	/**
	* Sets the calling user's manual presence.
	* Requires a configured user token; returns missing_user_token without
	* a network call when none is configured.
	* https://api.slack.com/methods/users.setPresence
	* @presence Either auto or away
	*/
	public struct function usersSetPresence( required string presence ) {
		return callAPI(
			endpoint  = "users.setPresence",
			params    = collect(
				args = arguments,
				keys = "presence"
			),
			tokenType = "user"
		);
	}

	/**
	* Retrieves identity information about the calling user.
	* Requires a configured user token; returns missing_user_token without
	* a network call when none is configured.
	* https://api.slack.com/methods/users.identity
	*/
	public struct function usersIdentity() {
		return callAPI(
			endpoint  = "users.identity",
			params    = collect(
				args = arguments,
				keys = ""
			),
			tokenType = "user"
		);
	}

	/**
	* Retrieves a user's profile information.
	* https://api.slack.com/methods/users.profile.get
	* @user ID of the user to fetch the profile for
	* @include_labels Include custom profile field labels in the response
	*/
	public struct function usersProfileGet(
		string  user,
		boolean include_labels
	) {
		return callAPI(
			endpoint  = "users.profile.get",
			params    = collect(
				args        = arguments,
				keys        = "user,include_labels",
				booleanKeys = "include_labels"
			),
			tokenType = "bot"
		);
	}

	/**
	* Sets a user's profile information, either as a whole profile or one
	* field at a time.
	* Requires a configured user token; returns missing_user_token without
	* a network call when none is configured.
	* https://api.slack.com/methods/users.profile.set
	* @user ID of the user to set the profile for
	* @profile Struct of profile fields to set, or a pre-built JSON string
	* @name Name of a single profile field to set. Requires value.
	* @value Value for the single profile field named by name
	*/
	public struct function usersProfileSet(
		string user,
		any    profile,
		string name,
		string value
	) {
		return callAPI(
			endpoint  = "users.profile.set",
			params    = collect(
				args     = arguments,
				keys     = "user,profile,name,value",
				jsonKeys = "profile"
			),
			tokenType = "user"
		);
	}

	/**
	* Opens a view for a user.
	* https://api.slack.com/methods/views.open
	* @view View payload struct, or a pre-built JSON string
	* @trigger_id Trigger ID from a user interaction, required unless interactivity_pointer is supplied
	* @interactivity_pointer Interactivity pointer from a user interaction, an alternative to trigger_id
	*/
	public struct function viewsOpen(
		required any view,
		string trigger_id,
		string interactivity_pointer
	) {
		return callAPI(
			endpoint  = "views.open",
			params    = collect(
				args     = arguments,
				keys     = "trigger_id,interactivity_pointer,view",
				jsonKeys = "view"
			),
			tokenType = "bot"
		);
	}

	/**
	* Updates an existing view.
	* https://api.slack.com/methods/views.update
	* @view View payload struct, or a pre-built JSON string
	* @view_id ID of the view to update
	* @external_id A unique identifier supplied when the view was opened or pushed, an alternative to view_id
	* @hash A string representing the view's state, to avoid race conditions
	*/
	public struct function viewsUpdate(
		required any view,
		string view_id,
		string external_id,
		string hash
	) {
		return callAPI(
			endpoint  = "views.update",
			params    = collect(
				args     = arguments,
				keys     = "view,view_id,external_id,hash",
				jsonKeys = "view"
			),
			tokenType = "bot"
		);
	}

	/**
	* Pushes a new view onto a user's view stack.
	* https://api.slack.com/methods/views.push
	* @view View payload struct, or a pre-built JSON string
	* @trigger_id Trigger ID from a user interaction, required unless interactivity_pointer is supplied
	* @interactivity_pointer Interactivity pointer from a user interaction, an alternative to trigger_id
	*/
	public struct function viewsPush(
		required any view,
		string trigger_id,
		string interactivity_pointer
	) {
		return callAPI(
			endpoint  = "views.push",
			params    = collect(
				args     = arguments,
				keys     = "trigger_id,interactivity_pointer,view",
				jsonKeys = "view"
			),
			tokenType = "bot"
		);
	}

	/**
	* Publishes a static view for a user's App Home.
	* https://api.slack.com/methods/views.publish
	* @user_id ID of the user to publish the view for
	* @view View payload struct, or a pre-built JSON string
	* @hash A string representing the view's state, to avoid race conditions
	*/
	public struct function viewsPublish(
		required string user_id,
		required any view,
		string hash
	) {
		return callAPI(
			endpoint  = "views.publish",
			params    = collect(
				args     = arguments,
				keys     = "user_id,view,hash",
				jsonKeys = "view"
			),
			tokenType = "bot"
		);
	}

	/**
	* Retrieves Do Not Disturb status for a user.
	* https://api.slack.com/methods/dnd.info
	* @user ID of the user to fetch Do Not Disturb status for
	* @team_id Encoded team ID, required if the token is workspace-scoped
	*/
	public struct function dndInfo(
		string user,
		string team_id
	) {
		return callAPI(
			endpoint  = "dnd.info",
			params    = collect(
				args = arguments,
				keys = "user,team_id"
			),
			tokenType = "bot"
		);
	}

	/**
	* Retrieves Do Not Disturb status for multiple users.
	* https://api.slack.com/methods/dnd.teamInfo
	* @users Comma-separated list of user IDs to fetch Do Not Disturb status for
	* @team_id Encoded team ID, required if the token is workspace-scoped
	*/
	public struct function dndTeamInfo(
		string users,
		string team_id
	) {
		return callAPI(
			endpoint  = "dnd.teamInfo",
			params    = collect(
				args = arguments,
				keys = "users,team_id"
			),
			tokenType = "bot"
		);
	}

	/**
	* Turns on Do Not Disturb snooze mode for the calling user.
	* Requires a configured user token; returns missing_user_token without
	* a network call when none is configured.
	* https://api.slack.com/methods/dnd.setSnooze
	* @num_minutes Number of minutes to snooze for
	*/
	public struct function dndSetSnooze( required numeric num_minutes ) {
		return callAPI(
			endpoint  = "dnd.setSnooze",
			params    = collect(
				args = arguments,
				keys = "num_minutes"
			),
			tokenType = "user"
		);
	}

	/**
	* Ends the calling user's snoozed Do Not Disturb session.
	* Requires a configured user token; returns missing_user_token without
	* a network call when none is configured.
	* https://api.slack.com/methods/dnd.endSnooze
	*/
	public struct function dndEndSnooze() {
		return callAPI(
			endpoint  = "dnd.endSnooze",
			params    = collect(
				args = arguments,
				keys = ""
			),
			tokenType = "user"
		);
	}

	/**
	* Ends the calling user's currently scheduled Do Not Disturb session.
	* Requires a configured user token; returns missing_user_token without
	* a network call when none is configured.
	* https://api.slack.com/methods/dnd.endDnd
	*/
	public struct function dndEndDnd() {
		return callAPI(
			endpoint  = "dnd.endDnd",
			params    = collect(
				args = arguments,
				keys = ""
			),
			tokenType = "user"
		);
	}

	/**
	* Retrieves information about a workspace.
	* https://api.slack.com/methods/team.info
	* @team Team ID to fetch information for, if applicable
	* @domain Team domain to fetch information for, if applicable
	*/
	public struct function teamInfo(
		string team,
		string domain
	) {
		return callAPI(
			endpoint  = "team.info",
			params    = collect(
				args = arguments,
				keys = "team,domain"
			),
			tokenType = "bot"
		);
	}

	/**
	* Retrieves a workspace's profile field definitions.
	* https://api.slack.com/methods/team.profile.get
	* @visibility Filter by field visibility: all, visible, or hidden
	*/
	public struct function teamProfileGet( string visibility ) {
		return callAPI(
			endpoint  = "team.profile.get",
			params    = collect(
				args = arguments,
				keys = "visibility"
			),
			tokenType = "bot"
		);
	}

	/**
	* Lists the custom emoji for a workspace.
	* https://api.slack.com/methods/emoji.list
	* @include_categories Include emoji categories in the response
	*/
	public struct function emojiList( boolean include_categories ) {
		return callAPI(
			endpoint  = "emoji.list",
			params    = collect(
				args        = arguments,
				keys        = "include_categories",
				booleanKeys = "include_categories"
			),
			tokenType = "bot"
		);
	}

	/**
	* Retrieves information about a bot user.
	* https://api.slack.com/methods/bots.info
	* @bot ID of the bot user to fetch information for
	* @team_id Encoded team ID, required if the token is workspace-scoped
	*/
	public struct function botsInfo(
		string bot,
		string team_id
	) {
		return callAPI(
			endpoint  = "bots.info",
			params    = collect(
				args = arguments,
				keys = "bot,team_id"
			),
			tokenType = "bot"
		);
	}

	/**
	* Checks authentication and identity for the configured token.
	* https://api.slack.com/methods/auth.test
	* @useUserToken Test the user token instead of the bot token. Never sent to Slack.
	*/
	public struct function authTest( boolean useUserToken = false ) {
		return callAPI(
			endpoint  = "auth.test",
			params    = collect(
				args = arguments,
				keys = ""
			),
			tokenType = arguments.useUserToken ? "user" : "bot"
		);
	}

	/**
	* Quotes and escapes a string for JSON output.
	* @value The string to escape
	*/
	private string function encodeJSONString( required string value ) {
		var out = arguments.value;
		out = replace( out, "\", "\\", "all" );
		out = replace( out, '"', '\"', "all" );
		out = replace( out, chr( 8 ),  "\b", "all" );
		out = replace( out, chr( 9 ),  "\t", "all" );
		out = replace( out, chr( 10 ), "\n", "all" );
		out = replace( out, chr( 12 ), "\f", "all" );
		out = replace( out, chr( 13 ), "\r", "all" );
		return '"' & out & '"';
	}

}
