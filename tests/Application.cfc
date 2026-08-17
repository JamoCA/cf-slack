component {

	this.name = "cfSlackTestSuite";

	variables.testRoot    = getDirectoryFromPath( getCurrentTemplatePath() );
	variables.projectRoot = getCanonicalPath( variables.testRoot & "../" );

	if ( right( variables.projectRoot, 1 ) neq "/" && right( variables.projectRoot, 1 ) neq "\" ) {
		variables.projectRoot = variables.projectRoot & "/";
	}

	this.mappings[ "/cfslack" ] = variables.projectRoot;
	this.mappings[ "/testbox" ] = variables.projectRoot & "testbox";

	public boolean function onRequestStart( required string targetPage ) {
		request.projectRoot = variables.projectRoot;
		return true;
	}

}
