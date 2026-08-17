component extends="testbox.system.BaseSpec" {

	function run() {

		describe( "cfSlack test harness", function() {

			it( "can instantiate the component", function() {
				var slack = new cfslack.cfSlack();
				expect( slack ).toBeInstanceOf( "cfSlack" );
			});

		});

	}

}
