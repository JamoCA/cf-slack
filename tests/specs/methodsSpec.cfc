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

		describe( "conversations methods", function() {

			beforeEach( function() {
				variables.slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot", userToken = "xoxp-user" ) );
				variables.slack.$( "sendHTTP" ).$results( [
					"statusCode":     "200 OK",
					"status_code":    200,
					"fileContent":    '{"ok":true}',
					"responseHeader": [:]
				] );
			});

			it( "conversationsList sends types and cursor", function() {
				variables.slack.conversationsList( types = "public_channel,private_channel", cursor = "dXNlcjpVMDYx", limit = 200 );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.list" );
				expect( call.formFields.types ).toBe( "public_channel,private_channel" );
				expect( call.formFields.cursor ).toBe( "dXNlcjpVMDYx" );
				expect( call.formFields.limit ).toBe( "200" );
			});

			it( "conversationsList omits everything unsupplied", function() {
				variables.slack.conversationsList();
				expect( structCount( lastCall().formFields ) ).toBe( 0 );
			});

			it( "conversationsHistory preserves oldest and latest timestamps", function() {
				variables.slack.conversationsHistory( channel = "C123", oldest = "1755394821.000300", latest = "1755398421.000100" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.history" );
				expect( call.formFields.oldest ).toBe( "1755394821.000300" );
				expect( call.formFields.latest ).toBe( "1755398421.000100" );
			});

			it( "conversationsCreate converts is_private", function() {
				variables.slack.conversationsCreate( name = "cfslack-test", is_private = true );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.create" );
				expect( call.formFields.is_private ).toBe( "true" );
			});

			it( "conversationsInvite sends a user list", function() {
				variables.slack.conversationsInvite( channel = "C123", users = "U123,U456" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.invite" );
				expect( call.formFields.users ).toBe( "U123,U456" );
			});

			it( "conversationsReplies targets the right endpoint", function() {
				variables.slack.conversationsReplies( channel = "C123", ts = "1755394821.000300" );
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/conversations.replies" );
			});

			it( "conversationsArchive targets the right endpoint", function() {
				variables.slack.conversationsArchive( channel = "C123" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.archive" );
				expect( call.formFields.channel ).toBe( "C123" );
			});

			it( "conversationsClose targets the right endpoint", function() {
				variables.slack.conversationsClose( channel = "C123" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.close" );
				expect( call.formFields.channel ).toBe( "C123" );
			});

			it( "conversationsInfo targets the right endpoint", function() {
				variables.slack.conversationsInfo( channel = "C123", include_num_members = true );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.info" );
				expect( call.formFields.channel ).toBe( "C123" );
				expect( call.formFields.include_num_members ).toBe( "true" );
			});

			it( "conversationsJoin targets the right endpoint", function() {
				variables.slack.conversationsJoin( channel = "C123" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.join" );
				expect( call.formFields.channel ).toBe( "C123" );
			});

			it( "conversationsKick targets the right endpoint", function() {
				variables.slack.conversationsKick( channel = "C123", user = "U123" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.kick" );
				expect( call.formFields.user ).toBe( "U123" );
			});

			it( "conversationsLeave targets the right endpoint", function() {
				variables.slack.conversationsLeave( channel = "C123" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.leave" );
				expect( call.formFields.channel ).toBe( "C123" );
			});

			it( "conversationsMark targets the right endpoint", function() {
				variables.slack.conversationsMark( channel = "C123", ts = "1755394821.000300" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.mark" );
				expect( call.formFields.ts ).toBe( "1755394821.000300" );
			});

			it( "conversationsMembers targets the right endpoint", function() {
				variables.slack.conversationsMembers( channel = "C123", limit = 50 );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.members" );
				expect( call.formFields.limit ).toBe( "50" );
			});

			it( "conversationsOpen targets the right endpoint", function() {
				variables.slack.conversationsOpen( users = "U123,U456", return_im = true );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.open" );
				expect( call.formFields.users ).toBe( "U123,U456" );
				expect( call.formFields.return_im ).toBe( "true" );
			});

			it( "conversationsRename targets the right endpoint", function() {
				variables.slack.conversationsRename( channel = "C123", name = "new-name" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.rename" );
				expect( call.formFields.name ).toBe( "new-name" );
			});

			it( "conversationsSetPurpose targets the right endpoint", function() {
				variables.slack.conversationsSetPurpose( channel = "C123", purpose = "team chatter" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.setPurpose" );
				expect( call.formFields.purpose ).toBe( "team chatter" );
			});

			it( "conversationsSetTopic targets the right endpoint", function() {
				variables.slack.conversationsSetTopic( channel = "C123", topic = "launch day" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.setTopic" );
				expect( call.formFields.topic ).toBe( "launch day" );
			});

			it( "conversationsUnarchive targets the right endpoint", function() {
				variables.slack.conversationsUnarchive( channel = "C123" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/conversations.unarchive" );
				expect( call.formFields.channel ).toBe( "C123" );
			});

		});

		describe( "users methods", function() {

			beforeEach( function() {
				variables.slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot", userToken = "xoxp-user" ) );
				variables.slack.$( "sendHTTP" ).$results( [
					"statusCode":     "200 OK",
					"status_code":    200,
					"fileContent":    '{"ok":true}',
					"responseHeader": [:]
				] );
			});

			it( "usersInfo uses the bot token", function() {
				variables.slack.usersInfo( user = "U123" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/users.info" );
				expect( call.token ).toBe( "xoxb-bot" );
			});

			it( "usersLookupByEmail sends the email", function() {
				variables.slack.usersLookupByEmail( email = "james@sunstarmedia.com" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/users.lookupByEmail" );
				expect( call.formFields.email ).toBe( "james@sunstarmedia.com" );
			});

			it( "usersProfileGet targets the dotted endpoint", function() {
				variables.slack.usersProfileGet( user = "U123" );
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/users.profile.get" );
			});

			it( "user token methods use the user token", function() {
				variables.slack.usersSetPresence( presence = "away" );
				expect( lastCall().token ).toBe( "xoxp-user" );

				variables.slack.usersIdentity();
				expect( lastCall().token ).toBe( "xoxp-user" );

				variables.slack.usersProfileSet( profile = [ "status_text": "heads down" ] );
				expect( lastCall().token ).toBe( "xoxp-user" );
			});

			it( "user token methods fail closed when no user token is configured", function() {
				var botOnly = new cfslack.cfSlack( botToken = "xoxb-bot" );

				expect( botOnly.usersSetPresence( presence = "away" ).error ).toBe( "missing_user_token" );
				expect( botOnly.usersIdentity().error ).toBe( "missing_user_token" );
				expect( botOnly.usersProfileSet( profile = [ "status_text": "x" ] ).error ).toBe( "missing_user_token" );
			});

			it( "usersProfileSet JSON encodes the profile", function() {
				variables.slack.usersProfileSet( profile = [ "status_text": "heads down", "status_emoji": ":no_bell:" ] );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/users.profile.set" );
				expect( call.formFields.profile ).toBe( '{"status_text":"heads down","status_emoji":":no_bell:"}' );
			});

			it( "usersList converts include_locale", function() {
				variables.slack.usersList( include_locale = true, limit = 100 );
				var call = lastCall();

				expect( call.formFields.include_locale ).toBe( "true" );
				expect( call.formFields.limit ).toBe( "100" );
			});

		});

		describe( "views methods", function() {

			beforeEach( function() {
				variables.slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot", userToken = "xoxp-user" ) );
				variables.slack.$( "sendHTTP" ).$results( [
					"statusCode":     "200 OK",
					"status_code":    200,
					"fileContent":    '{"ok":true}',
					"responseHeader": [:]
				] );
			});

			it( "viewsOpen sends trigger_id and an encoded view", function() {
				variables.slack.viewsOpen(
					trigger_id = "12345.98765.abcd",
					view       = [ "type": "modal", "title": [ "type": "plain_text", "text": "Deploy" ] ]
				);
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/views.open" );
				expect( call.formFields.trigger_id ).toBe( "12345.98765.abcd" );
				expect( call.formFields.view ).toBe( '{"type":"modal","title":{"type":"plain_text","text":"Deploy"}}' );
			});

			it( "viewsPublish sends user_id", function() {
				variables.slack.viewsPublish( user_id = "U123", view = [ "type": "home" ] );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/views.publish" );
				expect( call.formFields.user_id ).toBe( "U123" );
			});

			it( "viewsUpdate and viewsPush target their endpoints", function() {
				variables.slack.viewsUpdate( view_id = "V123", view = [ "type": "modal" ] );
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/views.update" );

				variables.slack.viewsPush( trigger_id = "12345.98765.abcd", view = [ "type": "modal" ] );
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/views.push" );
			});

		});

		describe( "dnd, team, emoji, bots, and auth methods", function() {

			beforeEach( function() {
				variables.slack = createMock( object = new cfslack.cfSlack( botToken = "xoxb-bot", userToken = "xoxp-user" ) );
				variables.slack.$( "sendHTTP" ).$results( [
					"statusCode":     "200 OK",
					"status_code":    200,
					"fileContent":    '{"ok":true}',
					"responseHeader": [:]
				] );
			});

			it( "dndInfo uses the bot token", function() {
				variables.slack.dndInfo( user = "U123" );
				var call = lastCall();

				expect( call.endpointURL ).toBe( "https://slack.com/api/dnd.info" );
				expect( call.token ).toBe( "xoxb-bot" );
			});

			it( "dnd write methods use the user token", function() {
				variables.slack.dndSetSnooze( num_minutes = 60 );
				expect( lastCall().token ).toBe( "xoxp-user" );
				expect( lastCall().formFields.num_minutes ).toBe( "60" );

				variables.slack.dndEndSnooze();
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/dnd.endSnooze" );
				expect( lastCall().token ).toBe( "xoxp-user" );

				variables.slack.dndEndDnd();
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/dnd.endDnd" );
				expect( lastCall().token ).toBe( "xoxp-user" );
			});

			it( "dndTeamInfo targets the right endpoint", function() {
				variables.slack.dndTeamInfo( users = "U123,U456" );
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/dnd.teamInfo" );
			});

			it( "teamInfo and teamProfileGet target their endpoints", function() {
				variables.slack.teamInfo();
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/team.info" );

				variables.slack.teamProfileGet();
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/team.profile.get" );
			});

			it( "emojiList and botsInfo target their endpoints", function() {
				variables.slack.emojiList();
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/emoji.list" );

				variables.slack.botsInfo( bot = "B123" );
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/bots.info" );
			});

			it( "authTest defaults to the bot token and can use the user token", function() {
				variables.slack.authTest();
				expect( lastCall().endpointURL ).toBe( "https://slack.com/api/auth.test" );
				expect( lastCall().token ).toBe( "xoxb-bot" );

				variables.slack.authTest( useUserToken = true );
				expect( lastCall().token ).toBe( "xoxp-user" );
			});

		});

	}

}
