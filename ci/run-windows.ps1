# Runs each case in its own process: a *-null case must crash with ArgumentNullException, every other case must load its page and stay up
param([Parameter(Mandatory)][string[]]$Cases)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force results | Out-Null
$exe = (Get-ChildItem -Recurse -Filter Repro.exe bin/Release | Select-Object -First 1).FullName
$failed = $false

foreach ($case in $Cases) {
	$log = Join-Path $PWD "results/windows-$case.log"
	$env:REPRO_CASE = $case
	$env:REPRO_LOG = $log
	$app = Start-Process $exe -PassThru

	foreach ($attempt in 1..60) {
		Start-Sleep -Seconds 1
		if ($app.HasExited -or ((Test-Path $log) -and (Select-String -Path $log -SimpleMatch "case=$case ALIVE" -Quiet))) { break }
	}

	$text = if (Test-Path $log) { Get-Content $log -Raw } else { '' }
	$exit = if ($app.HasExited) { '0x{0:X8}' -f $app.ExitCode } else { 'none' }
	$loaded = $text -match "case=$case PAGE "

	if ($case.EndsWith('-null')) {
		$expected = 'crashed with ArgumentNullException'
		$passed = $app.HasExited -and $text -match 'UNHANDLED[^\r\n]*System\.ArgumentNullException' -and $text -match 'System\.IO\.Path\.Combine' -and $text -match 'HybridWebViewHandler\.GetResponseStreamAsync' -and -not $loaded
	}
	else {
		$expected = 'the page loaded and the app is running'
		$passed = -not $app.HasExited -and $loaded -and $text -match "case=$case ALIVE"
	}

	if (-not $app.HasExited) { Stop-Process -Id $app.Id -Force }

	Write-Host "--- $case"
	Write-Host $text
	$result = if ($passed) { "AS EXPECTED: $expected" } else { "NOT AS EXPECTED: expected: $expected" }
	"RESULT windows case=$case $result (exit code $exit)" | Tee-Object -FilePath results/windows-results.txt -Append
	if (-not $passed) { $failed = $true }
}

if ($failed) { exit 1 }
