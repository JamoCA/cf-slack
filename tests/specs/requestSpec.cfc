component extends="testbox.system.BaseSpec" {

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

		});

	}

}
