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

			it( "returns the bot token by default", function() {
				var slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot" ) );
				var auth  = slack.$getProperty( name = "botToken", scope = "variables" );
				expect( auth ).toBe( "xoxb-bot" );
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

	}

}
