component extends="testbox.system.BaseSpec" {

	function lastCall() {
		return variables.slack.$callLog().sendHTTP[ arrayLen( variables.slack.$callLog().sendHTTP ) ];
	}

	function run() {

		describe( "chat methods", function() {

			beforeEach( function() {
				variables.slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot", userToken = "xoxp-user" ) );
				variables.slack.$( "sendHTTP" ).$results( [
					"statusCode":     "200 OK",
					"status_code":    200,
					"fileContent":    '{"ok":true}',
					"responseHeader": [:]
				] );
			});

			it( "chatPostMessage targets the right endpoint with required arguments only", function() {
				variables.slack.chatPostMessage( channel = "C123", text = "hello" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/chat.postMessage" );
				expect( call.formFields.channel ).toBe( "C123" );
				expect( call.formFields.text ).toBe( "hello" );
				expect( call.formFields ).notToHaveKey( "link_names" );
				expect( call.formFields ).notToHaveKey( "unfurl_links" );
				expect( call.formFields ).notToHaveKey( "parse" );
			});

			it( "chatPostMessage converts booleans and encodes blocks", function() {
				variables.slack.chatPostMessage(
					channel      = "C123",
					text         = "hello",
					link_names   = true,
					unfurl_links = false,
					blocks       = [ [ "type": "divider" ] ]
				);
				var call = lastCall();

				expect( call.formFields.link_names ).toBe( "true" );
				expect( call.formFields.unfurl_links ).toBe( "false" );
				expect( call.formFields.blocks ).toBe( '[{"type":"divider"}]' );
			});

			it( "chatPostMessage can use the user token", function() {
				variables.slack.chatPostMessage( channel = "C123", text = "hello", useUserToken = true );
				expect( lastCall().token ).toBe( "xoxp-user" );
			});

			it( "never sends as_user or useUserToken to Slack", function() {
				variables.slack.chatPostMessage( channel = "C123", text = "hello", useUserToken = true );
				var call = lastCall();

				expect( call.formFields ).notToHaveKey( "as_user" );
				expect( call.formFields ).notToHaveKey( "useUserToken" );
			});

			it( "chatUpdate preserves the timestamp exactly", function() {
				variables.slack.chatUpdate( channel = "C123", ts = "1755394821.000300", text = "edited" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/chat.update" );
				expect( call.formFields.ts ).toBe( "1755394821.000300" );
			});

			it( "chatDelete targets chat.delete", function() {
				variables.slack.chatDelete( channel = "C123", ts = "1755394821.000300" );
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/chat.delete" );
			});

			it( "chatPostEphemeral requires a user", function() {
				variables.slack.chatPostEphemeral( channel = "C123", user = "U123", text = "psst" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/chat.postEphemeral" );
				expect( call.formFields.user ).toBe( "U123" );
			});

			it( "chatMeMessage targets chat.meMessage", function() {
				variables.slack.chatMeMessage( channel = "C123", text = "waves" );
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/chat.meMessage" );
			});

			it( "chatGetPermalink targets chat.getPermalink", function() {
				variables.slack.chatGetPermalink( channel = "C123", message_ts = "1755394821.000300" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/chat.getPermalink" );
				expect( call.formFields.message_ts ).toBe( "1755394821.000300" );
			});

			it( "chatScheduleMessage sends post_at", function() {
				variables.slack.chatScheduleMessage( channel = "C123", text = "later", post_at = "1755398421" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/chat.scheduleMessage" );
				expect( call.formFields.post_at ).toBe( "1755398421" );
			});

			it( "chatDeleteScheduledMessage targets the right endpoint", function() {
				variables.slack.chatDeleteScheduledMessage( channel = "C123", scheduled_message_id = "Q123" );
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/chat.deleteScheduledMessage" );
			});

			it( "chatScheduledMessagesList targets the dotted endpoint", function() {
				variables.slack.chatScheduledMessagesList( channel = "C123" );
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/chat.scheduledMessages.list" );
			});

			it( "chatUnfurl encodes the unfurls map", function() {
				variables.slack.chatUnfurl(
					channel = "C123",
					ts      = "1755394821.000300",
					unfurls = [ "https://example.com": [ "text": "preview" ] ]
				);
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/chat.unfurl" );
				expect( call.formFields.unfurls ).toBe( '{"https://example.com":{"text":"preview"}}' );
			});

		});

	}

}
