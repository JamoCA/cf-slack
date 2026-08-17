component {

	this.name = "cfSlackExamples";

	variables.exampleRoot = getDirectoryFromPath( getCurrentTemplatePath() );
	variables.projectRoot = getCanonicalPath( variables.exampleRoot & "../" );

	if ( right( variables.projectRoot, 1 ) neq "/" && right( variables.projectRoot, 1 ) neq "\" ) {
		variables.projectRoot = variables.projectRoot & "/";
	}

	this.mappings[ "/cfslack" ] = variables.projectRoot;
	this.customTagPaths         = variables.projectRoot & "customtags";

	public boolean function onRequestStart( required string targetPage ) {
		request.projectRoot = variables.projectRoot;
		return true;
	}

}
