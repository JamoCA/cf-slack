# Runs the cfSlack test suite across every supported CFML engine.
#
# Servers are throwaway: --!saveSettings prevents any write back to
# server.json.
#
# box server start name=<newName> does NOT apply the directory's
# server.json when the name differs from the one saved there - it creates
# a fresh server definition with DEFAULT settings. Since every server here
# is started under a throwaway name, none of them inherit anything from
# server.json, including profile: development. CommandBox's default
# production security profile 404s /tests/runner.cfm, so profile=development
# is passed explicitly on every start command below. Skipping it produces a
# false failure on every single engine.
#
# directory=, never webroot= - webroot is silently ignored by box server
# start and the server boots against the wrong root with no error.

$ErrorActionPreference = "Stop"

$projectRoot = Split-Path -Parent $PSScriptRoot
$resultsDir  = Join-Path $PSScriptRoot "results"

if (-not (Test-Path $resultsDir)) {
	New-Item -ItemType Directory -Path $resultsDir | Out-Null
}

$engines = @(
	@{ name = "cfslack-acf2016"; cfengine = "adobe@2016"; port = 8516; java = "" },
	@{ name = "cfslack-acf2018"; cfengine = "adobe@2018"; port = 8518; java = "" },
	@{ name = "cfslack-acf2021"; cfengine = "adobe@2021"; port = 8521; java = "" },
	@{ name = "cfslack-acf2023"; cfengine = "adobe@2023"; port = 8523; java = "" },
	@{ name = "cfslack-acf2025"; cfengine = "adobe@2025"; port = 8525; java = "openjdk17" },
	@{ name = "cfslack-lucee5";  cfengine = "lucee@5";    port = 8505; java = "" },
	@{ name = "cfslack-lucee6";  cfengine = "lucee@6";    port = 8506; java = "" }
)

$results = @()

function Stop-And-Forget-Server {
	param( [string]$serverName )

	& box server stop name=$serverName 2>&1 | Out-String | Write-Host

	& box server forget name=$serverName --force 2>&1 | Out-String | Write-Host

	if ($LASTEXITCODE -ne 0) {
		Write-Host "forget failed for $serverName - checking for an orphaned runwar java process" -ForegroundColor Yellow
		Get-CimInstance Win32_Process -Filter "Name = 'java.exe'" |
			Where-Object { $_.CommandLine -and $_.CommandLine.Contains($serverName) } |
			ForEach-Object {
				Write-Host "Killing orphaned java.exe pid $($_.ProcessId)" -ForegroundColor Yellow
				Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
			}
		& box server forget name=$serverName --force 2>&1 | Out-String | Write-Host
	}
}

foreach ($engine in $engines) {
	Write-Host ""
	Write-Host "=== Starting $($engine.cfengine) as $($engine.name) on port $($engine.port) ===" -ForegroundColor Cyan

	$startArgsList = @(
		"server", "start",
		"name=$($engine.name)",
		"directory=$projectRoot",
		"cfengine=$($engine.cfengine)",
		"port=$($engine.port)",
		"profile=development",
		"--!saveSettings"
	)
	if ($engine.java -ne "") {
		$startArgsList += "javaVersion=$($engine.java)"
	}

	$startOutput = & box @startArgsList 2>&1 | Out-String
	Write-Host $startOutput
	$startExitCode = $LASTEXITCODE

	$base = "http://127.0.0.1:$($engine.port)"

	# Confirm which engine actually booted. Lucee spoofs
	# server.coldfusion.productversion as 2016,0,03,300357, so the
	# absence of server.lucee.version is the only reliable check.
	$engineInfo   = $null
	$actual       = "UNREACHABLE"
	$boolLiteral  = ""
	$boolJavacast = ""
	$strYes       = ""
	$strTrue      = ""

	for ($attempt = 1; $attempt -le 6; $attempt++) {
		try {
			$engineInfo = Invoke-RestMethod -Uri "$base/tests/engine.cfm" -TimeoutSec 60
			break
		} catch {
			Write-Host "engine.cfm not reachable yet (attempt $attempt): $($_.Exception.Message)" -ForegroundColor Yellow
			Start-Sleep -Seconds 10
		}
	}

	if ($null -ne $engineInfo) {
		if ($engineInfo.isLucee) {
			$actual = "Lucee $($engineInfo.luceeVersion)"
		} else {
			$actual = "$($engineInfo.acfProductName) $($engineInfo.acfVersion)"
		}
		$boolLiteral  = $engineInfo.classBoolLiteral
		$boolJavacast = $engineInfo.classBoolJavacast
		$strYes       = $engineInfo.classStringYes
		$strTrue      = $engineInfo.classStringTrue
	}

	$engineInfo | ConvertTo-Json | Out-File -FilePath (Join-Path $resultsDir "$($engine.name).engine.json") -Encoding utf8

	if ($null -eq $engineInfo) {
		$results += [PSCustomObject]@{
			Requested    = $engine.cfengine
			Actual       = "UNREACHABLE (start exit code $startExitCode)"
			Pass         = 0
			Fail         = 0
			Error        = "SERVER DID NOT BOOT"
			Skipped      = 0
			BoolLiteral  = ""
			BoolJavacast = ""
			StrYes       = ""
			StrTrue      = ""
		}
		Stop-And-Forget-Server -serverName $engine.name
		continue
	}

	try {
		$reportRaw = Invoke-RestMethod -Uri "$base/tests/runner.cfm?reporter=json&excludes=liveSpec" -TimeoutSec 600
		$reportRaw | ConvertTo-Json -Depth 20 | Out-File -FilePath (Join-Path $resultsDir "$($engine.name).report.json") -Encoding utf8

		$results += [PSCustomObject]@{
			Requested    = $engine.cfengine
			Actual       = $actual
			Pass         = $reportRaw.totalPass
			Fail         = $reportRaw.totalFail
			Error        = $reportRaw.totalError
			Skipped      = $reportRaw.totalSkipped
			BoolLiteral  = $boolLiteral
			BoolJavacast = $boolJavacast
			StrYes       = $strYes
			StrTrue      = $strTrue
		}
	} catch {
		$results += [PSCustomObject]@{
			Requested    = $engine.cfengine
			Actual       = $actual
			Pass         = 0
			Fail         = 0
			Error        = "SUITE DID NOT RUN: $($_.Exception.Message)"
			Skipped      = 0
			BoolLiteral  = $boolLiteral
			BoolJavacast = $boolJavacast
			StrYes       = $strYes
			StrTrue      = $strTrue
		}
	}

	Stop-And-Forget-Server -serverName $engine.name
}

Write-Host ""
Write-Host "=== Matrix results ===" -ForegroundColor Cyan
$results | Format-Table -AutoSize

$results | ConvertTo-Json -Depth 10 | Out-File -FilePath (Join-Path $resultsDir "summary.json") -Encoding utf8
