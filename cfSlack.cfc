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
		struct params    = [:],
		string tokenType = "bot",
		array  jsonParams = []
	) {
		var auth = resolveToken( arguments.tokenType );
		if ( !auth.ok ) {
			return auth;
		}
		return [ "ok": false, "error": "not_implemented" ];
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

}
