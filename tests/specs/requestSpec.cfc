component extends="testbox.system.BaseSpec" {

	/**
	* Builds a fake cfhttp result struct for mocking sendHTTP(). Declared as a
	* component method rather than a named function statement inside a
	* describe() closure: two nested named function statements sharing a name
	* across sibling describe closures fail to compile on Adobe ColdFusion 2016.
	* @status HTTP status code
	* @body Response body text
	* @headers Response headers struct
	*/
	private struct function fakeHTTP( numeric status = 200, string body = '{"ok":true}', struct headers = [:] ) {
		return [
			"statusCode":     arguments.status & " OK",
			"status_code":    arguments.status,
			"fileContent":    arguments.body,
			"responseHeader": arguments.headers
		];
	}

	function run() {

		describe( "cfSlack test harness", function() {

			it( "can instantiate the component", function() {
				var slack = new cfslack.cfSlack();
				expect( slack ).toBeInstanceOf( "cfSlack" );
			});

		});

		describe( "configuration", function() {

			it( "defaults baseURL and appends a trailing slash", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-1111111111-abcdef4f2a" );
				expect( slack.getMemento().baseURL ).toBe( "https://slack.com/api/" );

				var custom = new cfslack.cfSlack( botToken = "xoxb-1111111111-abcdef4f2a", baseURL = "https://example.com/api" );
				expect( custom.getMemento().baseURL ).toBe( "https://example.com/api/" );
			});

			it( "masks every secret in the memento", function() {
				var slack = new cfslack.cfSlack(
					botToken      = "xoxb-1111111111-abcdef4f2a",
					userToken     = "xoxp-2222222222-fedcba9876",
					signingSecret = "signing-secret-placeholder",
					clientSecret  = "client-secret-placeholder"
				);
				var memento = slack.getMemento();

				expect( memento.botToken ).toBe( "xoxb-...4f2a" );
				expect( memento.userToken ).toBe( "xoxp-...9876" );
				expect( memento.signingSecret ).toBe( "...lder" );
				expect( memento.clientSecret ).toBe( "...lder" );
			});

			it( "returns an empty string for an unset secret", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-1111111111-abcdef4f2a" );
				expect( slack.getMemento().userToken ).toBe( "" );
			});

			it( "never exposes a raw token", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-1111111111-abcdef4f2a" );
				expect( serializeJSON( slack.getMemento() ) ).notToInclude( "1111111111" );
			});

			it( "accepts a jsonUtil component path and instantiates it", function() {
				var slack = new cfslack.cfSlack(
					botToken = "xoxb-1111111111-abcdef4f2a",
					jsonUtil = "cfslack.tests.specs.stubs.JSONUtilStub"
				);
				expect( slack.getMemento().jsonUtil ).toInclude( "JSONUtilStub" );
			});

			it( "accepts an already instantiated jsonUtil", function() {
				var stub  = new cfslack.tests.specs.stubs.JSONUtilStub();
				var slack = new cfslack.cfSlack( botToken = "xoxb-1111111111-abcdef4f2a", jsonUtil = stub );
				expect( slack.getMemento().jsonUtil ).toInclude( "JSONUtilStub" );
			});

			it( "reveals no more than the last four characters of an unprefixed secret", function() {
				var slack = new cfslack.cfSlack(
					botToken      = "xoxb-1111111111-abcdef4f2a",
					signingSecret = "abcdefghijk"
				);
				var masked = slack.getMemento().signingSecret;

				expect( masked ).notToInclude( left( "abcdefghijk", 5 ) );
				expect( masked ).toBe( "...hijk" );
			});

			it( "does not throw for an eleven-character secret", function() {
				expect( function() {
					var slack = new cfslack.cfSlack(
						botToken      = "xoxb-1111111111-abcdef4f2a",
						signingSecret = "abcdefghijk"
					);
					slack.getMemento();
				} ).notToThrow();
			});

		});

		describe( "token resolution", function() {

			it( "bot tokenType returns ok true with the bot token", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-configured" );
				makePublic( slack, "resolveToken" );
				var auth = slack.resolveToken( "bot" );
				expect( auth.ok ).toBeTrue();
				expect( auth.token ).toBe( "xoxb-configured" );
			});

			it( "user tokenType returns ok true with the user token", function() {
				var slack = new cfslack.cfSlack( userToken = "xoxp-configured" );
				makePublic( slack, "resolveToken" );
				var auth = slack.resolveToken( "user" );
				expect( auth.ok ).toBeTrue();
				expect( auth.token ).toBe( "xoxp-configured" );
			});

			it( "invalid tokenType returns invalid_token_type error", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-bot" );
				makePublic( slack, "resolveToken" );
				var result = slack.resolveToken( "users" );
				expect( result.ok ).toBeFalse();
				expect( result.error ).toBe( "invalid_token_type" );
				expect( structKeyExists( result, "token" ) ).toBeFalse();
			});

			it( "failure structs do not contain a token key", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-bot" );
				makePublic( slack, "resolveToken" );
				var failResult = slack.resolveToken( "user" );
				expect( failResult.ok ).toBeFalse();
				expect( structKeyExists( failResult, "token" ) ).toBeFalse();
			});

			it( "reports a missing bot token without calling out", function() {
				var slack  = new cfslack.cfSlack( userToken = "xoxp-user" );
				var result = slack.callAPI( endpoint = "auth.test" );
				expect( result.ok ).toBeFalse();
				expect( result.error ).toBe( "missing_bot_token" );
			});

			it( "reports a missing user token without calling out", function() {
				var slack  = new cfslack.cfSlack( botToken = "xoxb-bot" );
				var result = slack.callAPI( endpoint = "dnd.setSnooze", tokenType = "user" );
				expect( result.ok ).toBeFalse();
				expect( result.error ).toBe( "missing_user_token" );
			});

		});

		describe( "boolean conversion", function() {

			it( "converts booleans to lowercase literals, never YES or NO", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-bot" );
				makePublic( slack, "boolToString" );

				var trueResult  = slack.boolToString( javacast( "boolean", true ) );
				var falseResult = slack.boolToString( javacast( "boolean", false ) );

				expect( trueResult ).toBe( "true" );
				expect( falseResult ).toBe( "false" );
			});

		});

		describe( "parameter assembly", function() {

			it( "omits arguments that were not supplied", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-bot" );
				makePublic( slack, "collect" );
				var args  = [ "channel": "C123" ];
				var built = slack.collect( args = args, keys = "channel,text,thread_ts" );

				expect( built ).toHaveKey( "channel" );
				expect( built ).notToHaveKey( "text" );
				expect( built ).notToHaveKey( "thread_ts" );
				expect( structCount( built ) ).toBe( 1 );
			});

			it( "converts declared boolean keys", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-bot" );
				makePublic( slack, "collect" );
				var args  = [ "channel": "C123", "link_names": javacast( "boolean", true ), "unfurl_links": javacast( "boolean", false ) ];
				var built = slack.collect(
					args        = args,
					keys        = "channel,link_names,unfurl_links",
					booleanKeys = "link_names,unfurl_links"
				);

				expect( built.link_names ).toBe( "true" );
				expect( built.unfurl_links ).toBe( "false" );
			});

			it( "leaves a numeric looking string untouched", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-bot" );
				makePublic( slack, "collect" );
				var args  = [ "channel": "C123", "ts": "1755394821.000300" ];
				var built = slack.collect( args = args, keys = "channel,ts" );

				expect( built.ts ).toBe( "1755394821.000300" );
			});

			it( "preserves key order", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-bot" );
				makePublic( slack, "collect" );
				var args  = [ "text": "hello", "channel": "C123", "ts": "1" ];
				var built = slack.collect( args = args, keys = "channel,ts,text" );

				expect( structKeyList( built ) ).toBe( "channel,ts,text" );
			});

		});

		describe( "JSON serialization", function() {

			it( "passes a pre-built JSON string through untouched", function() {
				var slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot" ) );
				makePublic( slack, "encodeComplex" );
				var json  = '[{"type":"section"}]';
				expect( slack.encodeComplex( json ) ).toBe( json );
			});

			it( "quotes a numeric looking string inside a block", function() {
				var slack  = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot" ) );
				makePublic( slack, "encodeComplex" );
				var blocks = [ [ "type": "mrkdwn", "text": "90210" ] ];

				expect( slack.encodeComplex( blocks ) ).toBe( '[{"type":"mrkdwn","text":"90210"}]' );
			});

			it( "emits real booleans unquoted", function() {
				var slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot" ) );
				makePublic( slack, "encodeComplex" );
				var view  = [ "clear_on_close": javacast( "boolean", true ) ];

				expect( slack.encodeComplex( view ) ).toBe( '{"clear_on_close":true}' );
			});

			it( "quotes strings that merely look boolean-ish", function() {
				var slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot" ) );
				makePublic( slack, "encodeComplex" );
				var value = [ "yes_field": "yes", "no_field": "no", "true_field": "true", "false_field": "false" ];

				expect( slack.encodeComplex( value ) ).toBe( '{"yes_field":"yes","no_field":"no","true_field":"true","false_field":"false"}' );
			});

			it( "escapes quotes, backslashes, and control characters", function() {
				var slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot" ) );
				makePublic( slack, "encodeComplex" );
				var value = [ "text": 'a "quote" and a \ and a' & chr( 10 ) & "newline" ];

				expect( slack.encodeComplex( value ) ).toBe( '{"text":"a \"quote\" and a \\ and a\nnewline"}' );
			});

			it( "produces valid JSON for a nested Block Kit payload", function() {
				var slack  = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot" ) );
				makePublic( slack, "encodeComplex" );
				var blocks = [
					[ "type": "section", "text": [ "type": "mrkdwn", "text": "*Deploy* finished" ] ],
					[ "type": "context", "elements": [ [ "type": "mrkdwn", "text": "build 90210" ] ] ]
				];
				var encoded = slack.encodeComplex( blocks );

				expect( isJSON( encoded ) ).toBeTrue();
				var round = deserializeJSON( encoded );
				expect( round[ 2 ].elements[ 1 ].text ).toBe( "build 90210" );
			});

			it( "delegates to jsonUtil when one is configured", function() {
				var stub  = new cfslack.tests.specs.stubs.JSONUtilStub();
				var slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot", jsonUtil = stub ) );
				makePublic( slack, "encodeComplex" );

				expect( slack.encodeComplex( [ [ "type": "section" ] ] ) ).toBe( '{"__stub":true}' );
				expect( stub.getLastStrictMapping() ).toBeTrue();
			});

			it( "never calls native serializeJSON on a payload", function() {
				var slack   = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot" ) );
				makePublic( slack, "encodeComplex" );
				var encoded = slack.encodeComplex( [ "zip": "94103" ] );

				expect( encoded ).toBe( '{"zip":"94103"}' );
				expect( encoded ).notToInclude( ':94103' );
			});

			it( "never emits YES or NO for a bare boolean literal", function() {
				var slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot" ) );
				makePublic( slack, "encodeComplex" );
				expect( slack.encodeComplex( [ "flag": true ] ) ).notToInclude( "YES" );

				makePublic( slack, "collect" );
				var built = slack.collect( args = [ "flag": true ], keys = "flag" );
				expect( built.flag ).notToInclude( "YES" );
			});

		});

		describe( "response normalization", function() {

			beforeEach( function() {
				variables.slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot" ) );
			});

			it( "returns Slack's response verbatim on success", function() {
				variables.slack.$( "sendHTTP" ).$results( fakeHTTP( body = '{"ok":true,"ts":"1755394821.000300"}' ) );
				var result = variables.slack.callAPI( endpoint = "chat.postMessage", params = [ "channel": "C1" ] );

				expect( result.ok ).toBeTrue();
				expect( result.ts ).toBe( "1755394821.000300" );
			});

			it( "surfaces a rate limit with retryAfter", function() {
				variables.slack.$( "sendHTTP" ).$results(
					fakeHTTP( status = 429, body = '{"ok":false,"error":"ratelimited"}', headers = [ "Retry-After": "30" ] )
				);
				var result = variables.slack.callAPI( endpoint = "conversations.list" );

				expect( result.ok ).toBeFalse();
				expect( result.error ).toBe( "ratelimited" );
				expect( result.retryAfter ).toBe( 30 );
				expect( result.statusCode ).toBe( 429 );
			});

			it( "reports an HTTP error", function() {
				variables.slack.$( "sendHTTP" ).$results( fakeHTTP( status = 500, body = "<html>gateway</html>" ) );
				var result = variables.slack.callAPI( endpoint = "chat.postMessage" );

				expect( result.ok ).toBeFalse();
				expect( result.error ).toBe( "http_error" );
				expect( result.statusCode ).toBe( 500 );
				expect( result.raw ).toInclude( "gateway" );
			});

			it( "reports a connection failure", function() {
				variables.slack.$( "sendHTTP" ).$results(
					[ "statusCode": "Connection Failure", "fileContent": "Connection Failure", "responseHeader": [:] ]
				);
				var result = variables.slack.callAPI( endpoint = "chat.postMessage" );

				expect( result.ok ).toBeFalse();
				expect( result.error ).toBe( "connection_failure" );
				expect( result.detail ).toBe( "Connection Failure" );
				expect( result.statusCode ).toBe( 0 );
			});

			it( "reports an unparseable body", function() {
				variables.slack.$( "sendHTTP" ).$results( fakeHTTP( body = "not json at all" ) );
				var result = variables.slack.callAPI( endpoint = "chat.postMessage" );

				expect( result.ok ).toBeFalse();
				expect( result.error ).toBe( "invalid_response" );
				expect( result.raw ).toBe( "not json at all" );
			});

			it( "reports a JSON body that is not an object", function() {
				variables.slack.$( "sendHTTP" ).$results( fakeHTTP( body = '[1,2,3]' ) );
				var result = variables.slack.callAPI( endpoint = "chat.postMessage" );

				expect( result.ok ).toBeFalse();
				expect( result.error ).toBe( "invalid_response" );
			});

			it( "reports an HTTP 200 JSON object body with no ok key", function() {
				variables.slack.$( "sendHTTP" ).$results( fakeHTTP( body = '{"message":"blocked by policy"}' ) );
				var result = variables.slack.callAPI( endpoint = "chat.postMessage" );

				expect( result.ok ).toBeFalse();
				expect( result.error ).toBe( "invalid_response" );
				expect( result.statusCode ).toBe( 200 );
				expect( result.raw ).toBe( '{"message":"blocked by policy"}' );
			});

		});

		describe( "outgoing request", function() {

			beforeEach( function() {
				variables.slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot", userToken = "xoxp-user" ) );
				variables.slack.$( "sendHTTP" ).$results( [
					"statusCode":     "200 OK",
					"status_code":    200,
					"fileContent":    '{"ok":true}',
					"responseHeader": [:]
				] );
			});

			it( "sends the endpoint appended to the base URL", function() {
				variables.slack.callAPI( endpoint = "chat.postMessage", params = [ "channel": "C1" ] );
				var call = variables.slack.$callLog().sendHTTP[ 1 ];

				expect( call.endpointURL ).toBe( "https://slack.com/api/chat.postMessage" );
			});

			it( "sends the bot token by default and the user token on request", function() {
				variables.slack.callAPI( endpoint = "auth.test" );
				expect( variables.slack.$callLog().sendHTTP[ 1 ].token ).toBe( "xoxb-bot" );

				variables.slack.callAPI( endpoint = "dnd.setSnooze", tokenType = "user" );
				expect( variables.slack.$callLog().sendHTTP[ 2 ].token ).toBe( "xoxp-user" );
			});

			it( "transmits a timestamp as an unmodified string", function() {
				variables.slack.callAPI(
					endpoint = "chat.update",
					params   = [ "channel": "C1", "ts": "1755394821.000300", "text": "x" ]
				);
				var call = variables.slack.$callLog().sendHTTP[ 1 ];

				expect( call.formFields.ts ).toBe( "1755394821.000300" );
			});

			it( "JSON encodes only the declared complex parameters", function() {
				variables.slack.callAPI(
					endpoint   = "chat.postMessage",
					params     = [ "channel": "C1", "blocks": [ [ "type": "divider" ] ] ],
					jsonParams = [ "blocks" ]
				);
				var call = variables.slack.$callLog().sendHTTP[ 1 ];

				expect( call.formFields.channel ).toBe( "C1" );
				expect( call.formFields.blocks ).toBe( '[{"type":"divider"}]' );
			});

		});

		describe( "request headers", function() {

			it( "builds the Authorization header as Bearer plus the exact token", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-bot" );
				makePublic( slack, "buildRequestHeaders" );
				var headers = slack.buildRequestHeaders( "xoxb-test-token" );

				expect( headers.Authorization ).toBe( "Bearer xoxb-test-token" );
			});

			it( "sets the User-Agent header from configuration, not a hardcoded constant", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-bot" );
				makePublic( slack, "buildRequestHeaders" );
				expect( slack.buildRequestHeaders( "xoxb-bot" )[ "User-Agent" ] ).toBe( "cfSlack/1.0.0" );

				var custom = new cfslack.cfSlack( botToken = "xoxb-bot", userAgent = "my-custom-agent/2.0" );
				makePublic( custom, "buildRequestHeaders" );
				expect( custom.buildRequestHeaders( "xoxb-bot" )[ "User-Agent" ] ).toBe( "my-custom-agent/2.0" );
			});

			it( "sets the Accept header to application/json", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-bot" );
				makePublic( slack, "buildRequestHeaders" );
				var headers = slack.buildRequestHeaders( "xoxb-bot" );

				expect( headers.Accept ).toBe( "application/json" );
			});

			it( "buildRequestHeaders returns exactly three headers", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-bot" );
				makePublic( slack, "buildRequestHeaders" );
				var headers = slack.buildRequestHeaders( "xoxb-bot" );

				expect( structCount( headers ) ).toBe( 3 );
			});

			it( "adds a Content-Type header only when there are no form fields", function() {
				var slack = new cfslack.cfSlack( botToken = "xoxb-bot" );
				makePublic( slack, "resolveOutgoingHeaders" );

				var emptyBody = slack.resolveOutgoingHeaders( "xoxb-bot", [:] );
				expect( emptyBody ).toHaveKey( "Content-Type" );
				expect( emptyBody[ "Content-Type" ] ).toBe( "application/x-www-form-urlencoded" );

				var withFields = slack.resolveOutgoingHeaders( "xoxb-bot", [ "channel": "C1" ] );
				expect( withFields ).notToHaveKey( "Content-Type" );
			});

		});

	}

}
