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
		var headers    = buildRequestHeaders( arguments.token );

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
		if ( !isStruct( parsed ) ) {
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
	* Internal JSON builder. Every scalar is quoted except real booleans,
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
