/**
* Stand-in for JSONUtil. Records the last call and returns a marker
* so specs can prove the seam was used rather than the internal builder.
*/
component output="false" {

	variables.lastValue        = "";
	variables.lastStringNumbers = false;

	public string function serializeJSON( required any var, boolean stringNumbers = false ) {
		variables.lastValue         = arguments.var;
		variables.lastStringNumbers = arguments.stringNumbers;
		return '{"__stub":true}';
	}

	public any function getLastValue() {
		return variables.lastValue;
	}

	public boolean function getLastStringNumbers() {
		return variables.lastStringNumbers;
	}

}
