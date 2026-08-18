<cfsetting showdebugoutput="false">
<cfscript>
	// Defaults, overwritten below only when tests/slack.properties.cfm exists
	// and is populated. That file is gitignored and is absent on a fresh
	// clone, so this page must never explode when it is missing.
	slackInfo = [
		"botToken":      "",
		"userToken":     "",
		"signingSecret": "",
		"testChannel":   "",
		"testUser":      ""
	];

	propertiesPath = request.projectRoot & "tests/slack.properties.cfm";

	if ( fileExists( propertiesPath ) ) {
		include "../tests/slack.properties.cfm";
	}

	credentialsReady = len( trim( slackInfo.botToken ) ) && len( trim( slackInfo.testChannel ) );
</cfscript>

<h1>cfSlack examples</h1>

<cfif !credentialsReady>
	<cfoutput>
	<p>No Slack credentials are configured yet, so this example cannot make any live calls.</p>
	<p>To run it against a real workspace:</p>
	<ol>
		<li>Create a Slack app from the manifest at <code>slack-app-manifest.yml</code> (project root).</li>
		<li>Install the app to a workspace and collect its bot token (and, optionally, a user token).</li>
		<li>Copy <code>tests/slack.properties.cfm.template</code> to <code>tests/slack.properties.cfm</code> and fill in at least <code>botToken</code> and <code>testChannel</code>.</li>
		<li>Reload this page.</li>
	</ol>
	<p><code>tests/slack.properties.cfm</code> is gitignored and is never committed to the repository.</p>
	</cfoutput>
	<cfabort>
</cfif>

<cfscript>
	slack = new cfslack.cfSlack(
		botToken  = slackInfo.botToken,
		userToken = slackInfo.userToken
	);

	targetChannel = slackInfo.testChannel;

	// Passed to every cf_dump call below. getMemento() already masks
	// secrets, so this is defense in depth on pages likely to be
	// screen-shared or pasted into a question.
	secretKeys = "botToken,userToken,signingSecret,clientSecret";
</cfscript>

<h2>Configuration</h2>
<cf_dump var="#slack.getMemento()#" blacklist="#secretKeys#" label="Configuration">

<h2>Authentication</h2>
<cfscript>
	authResult = slack.authTest();
</cfscript>
<cf_dump var="#authResult#" blacklist="#secretKeys#" label="auth.test">

<h2>Plain message</h2>
<cfscript>
	posted = slack.chatPostMessage(
		channel = targetChannel,
		text    = "Hello from cfSlack"
	);
</cfscript>
<cf_dump var="#posted#" blacklist="#secretKeys#" label="chat.postMessage">

<h2>Block Kit message</h2>
<cfscript>
	blockPost = slack.chatPostMessage(
		channel = targetChannel,
		text    = "Deploy finished",
		blocks  = [
			[ "type": "section", "text": [ "type": "mrkdwn", "text": "*Deploy* finished" ] ],
			[ "type": "context", "elements": [ [ "type": "mrkdwn", "text": "build 90210" ] ] ]
		]
	);
</cfscript>
<cf_dump var="#blockPost#" blacklist="#secretKeys#" label="chat.postMessage with blocks">

<h2>Threaded reply</h2>
<cfscript>
	reply = "";
	if ( posted.ok ) {
		reply = slack.chatPostMessage(
			channel   = targetChannel,
			text      = "Replying in thread",
			thread_ts = posted.ts
		);
	}
</cfscript>
<cf_dump var="#reply#" blacklist="#secretKeys#" label="threaded reply">

<h2>Error handling</h2>
<cfscript>
	// This intentionally fails: no channel named "C-does-not-exist" exists.
	// The point of the library's contract is that this returns ok = false
	// with an error code rather than throwing.
	failed = slack.chatPostMessage(
		channel = "C-does-not-exist",
		text    = "This will fail"
	);
</cfscript>
<cf_dump var="#failed#" blacklist="#secretKeys#" label="expected failure">
<cfoutput>
	<p>
		ok: #encodeForHTML( failed.ok ? "true" : "false" )#,
		error: #encodeForHTML( structKeyExists( failed, "error" ) ? failed.error : "(none)" )#
	</p>
</cfoutput>
