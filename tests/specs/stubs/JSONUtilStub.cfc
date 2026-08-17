/**
* Stand-in for JSONUtil. Records the last call and returns a marker
* so specs can prove the seam was used rather than the internal builder.
* Signature matches the real JSONUtil.cfc (Nathan Mische / cfjson,
* Apache License 2.0): serializeJSON( var, serializeQueryByColumns, strictMapping ).
* There is no stringNumbers argument on the real component.
*/
component output="false" {

	variables.lastValue          = "";
	variables.lastStrictMapping  = false;

	public string function serializeJSON( required any var, boolean serializeQueryByColumns = false, boolean strictMapping = false ) {
		variables.lastValue         = arguments.var;
		variables.lastStrictMapping = arguments.strictMapping;
		return '{"__stub":true}';
	}

	public any function getLastValue() {
		return variables.lastValue;
	}

	public boolean function getLastStrictMapping() {
		return variables.lastStrictMapping;
	}

}
