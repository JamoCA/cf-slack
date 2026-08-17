<cfsetting showdebugoutput="false" enablecfoutputonly="true">
<cfscript>
	boolLiteral   = true;
	boolJavacast  = javacast( "boolean", true );
	stringYes     = "yes";
	stringTrue    = "true";

	engineInfo = [
		"isLucee":            structKeyExists( server, "lucee" ),
		"luceeVersion":       structKeyExists( server, "lucee" ) ? server.lucee.version : "",
		"acfProductName":     server.coldfusion.productname,
		"acfVersion":         server.coldfusion.productversion,
		"jvm":                structKeyExists( server, "java" ) ? server.java.version : "",
		"classBoolLiteral":   boolLiteral.getClass().getName(),
		"classBoolJavacast":  boolJavacast.getClass().getName(),
		"classStringYes":     stringYes.getClass().getName(),
		"classStringTrue":    stringTrue.getClass().getName()
	];
	writeOutput( serializeJSON( engineInfo ) );
</cfscript>
