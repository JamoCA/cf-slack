<cfsetting showdebugoutput="false" enablecfoutputonly="true">
<cfscript>
	engineInfo = [
		"isLucee":        structKeyExists( server, "lucee" ),
		"luceeVersion":   structKeyExists( server, "lucee" ) ? server.lucee.version : "",
		"acfProductName": server.coldfusion.productname,
		"acfVersion":     server.coldfusion.productversion,
		"jvm":            structKeyExists( server, "java" ) ? server.java.version : ""
	];
	writeOutput( serializeJSON( engineInfo ) );
</cfscript>
