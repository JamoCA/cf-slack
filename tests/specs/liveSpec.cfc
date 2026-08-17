/**
* Live verification suite against the real Slack API.
*
* Self-skips completely when tests/slack.properties.cfm is absent (the
* normal state on a fresh clone, since that file is gitignored), or when
* the file exists but the bot token or test channel is blank. Every spec
* here talks to a real Slack workspace when credentials are present, so
* anything a spec creates it must also delete.
*
* Note: it() calls below use argumentCollection-style all-named arguments
* (title=, body=, skip=) rather than mixing positional and named arguments.
* Adobe ColdFusion 2016 fails to compile a call that mixes positional
* arguments with a trailing named argument (verified: it( "title", function(){}, skip = x )
* throws "Invalid CFML construct found ... ColdFusion was looking at the
* following text: ="), even though Lucee accepts it.
*/
component extends="testbox.system.BaseSpec" {

	/**
	* Safe error text for assertion messages. structKeyExists rather than
	* the elvis operator, since the "error" key is genuinely absent on a
	* successful response.
	*/
	function errorText( required struct result ) {
		return structKeyExists( arguments.result, "error" ) ? arguments.result.error : "";
	}

	function run() {

		var specDir  = getDirectoryFromPath( getCurrentTemplatePath() );
		var testsDir = getCanonicalPath( specDir & "../" );
		if ( right( testsDir, 1 ) neq "/" && right( testsDir, 1 ) neq "\" ) {
			testsDir = testsDir & "/";
		}
		var propertiesPath = testsDir & "slack.properties.cfm";

		variables.slackInfo = [
			"botToken":      "",
			"userToken":     "",
			"signingSecret": "",
			"testChannel":   "",
			"testUser":      ""
		];

		if ( fileExists( propertiesPath ) ) {
			include "../slack.properties.cfm";
		}

		variables.hasCreds = len( trim( variables.slackInfo.botToken ) ) && len( trim( variables.slackInfo.testChannel ) );

		variables.slack = new cfslack.cfSlack(
			botToken  = variables.slackInfo.botToken,
			userToken = variables.slackInfo.userToken
		);

		describe( "live workspace", function() {

			it(
				title = "authenticates",
				skip  = !variables.hasCreds,
				body  = function() {
					var result = variables.slack.authTest();

					expect( result.ok ).toBeTrue( "auth.test failed: " & errorText( result ) );
					expect( result ).toHaveKey( "team" );
					expect( result ).toHaveKey( "bot_id" );
				}
			);

			it(
				title = "posts, updates, and deletes a message",
				skip  = !variables.hasCreds,
				body  = function() {
					var posted = variables.slack.chatPostMessage(
						channel = variables.slackInfo.testChannel,
						text    = "cfSlack live test"
					);
					expect( posted.ok ).toBeTrue( "postMessage failed: " & errorText( posted ) );
					expect( posted ).toHaveKey( "ts" );

					var updated = variables.slack.chatUpdate(
						channel = variables.slackInfo.testChannel,
						ts      = posted.ts,
						text    = "cfSlack live test (edited)"
					);
					expect( updated.ok ).toBeTrue( "update failed: " & errorText( updated ) );

					var removed = variables.slack.chatDelete(
						channel = variables.slackInfo.testChannel,
						ts      = posted.ts
					);
					expect( removed.ok ).toBeTrue( "delete failed: " & errorText( removed ) );
				}
			);

			it(
				title = "posts a Block Kit message and cleans up",
				skip  = !variables.hasCreds,
				body  = function() {
					var posted = variables.slack.chatPostMessage(
						channel = variables.slackInfo.testChannel,
						text    = "Deploy finished",
						blocks  = [
							[ "type": "section", "text": [ "type": "mrkdwn", "text": "*Deploy* finished" ] ],
							[ "type": "context", "elements": [ [ "type": "mrkdwn", "text": "build 90210" ] ] ]
						]
					);
					expect( posted.ok ).toBeTrue( "block post failed: " & errorText( posted ) );

					variables.slack.chatDelete( channel = variables.slackInfo.testChannel, ts = posted.ts );
				}
			);

			it(
				title = "lists conversations and users",
				skip  = !variables.hasCreds,
				body  = function() {
					var channels = variables.slack.conversationsList( types = "public_channel", limit = 10 );
					expect( channels.ok ).toBeTrue( "conversations.list failed: " & errorText( channels ) );
					expect( channels ).toHaveKey( "channels" );

					var people = variables.slack.usersList( limit = 10 );
					expect( people.ok ).toBeTrue( "users.list failed: " & errorText( people ) );
				}
			);

			it(
				title = "reads team info and emoji",
				skip  = !variables.hasCreds,
				body  = function() {
					var team  = variables.slack.teamInfo();
					var emoji = variables.slack.emojiList();

					expect( team.ok ).toBeTrue( "team.info failed: " & errorText( team ) );
					expect( emoji.ok ).toBeTrue( "emoji.list failed: " & errorText( emoji ) );
				}
			);

		});

	}

}
