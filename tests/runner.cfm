<cfsetting showdebugoutput="false" enablecfoutputonly="true">
<cfparam name="url.reporter"  default="simple">
<cfparam name="url.directory" default="cfslack.tests.specs">
<cfparam name="url.recurse"   default="true">
<cfparam name="url.excludes"  default="">
<cfscript>
	function excludeFilter( required string specPath ) {
		if ( !len( url.excludes ) ) {
			return true;
		}
		for ( var token in listToArray( url.excludes ) ) {
			if ( arguments.specPath contains token ) {
				return false;
			}
		}
		return true;
	}

	directoryOptions = [
		"mapping": url.directory,
		"recurse": url.recurse
	];

	if ( len( url.excludes ) ) {
		directoryOptions[ "filter" ] = excludeFilter;
	}

	testRunner = new testbox.system.TestBox( directory = directoryOptions );
	writeOutput( testRunner.run( reporter = url.reporter ) );
</cfscript>
