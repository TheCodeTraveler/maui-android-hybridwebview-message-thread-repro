# Runs each case in its own process: the event must arrive on the UI thread and the app must stay up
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
	$expected = 'the message arrived on the UI thread and the app is running'
	# An alert stays open, so those cases never reach HANDLED
	$passed = -not $app.HasExited -and $text -match "case=$case RECEIVED mainThread=True" -and $text -match "case=$case ALIVE" -and ($case.StartsWith('alert') -or $text -match "case=$case HANDLED")

	if (-not $app.HasExited) { Stop-Process -Id $app.Id -Force }

	Write-Host "--- $case"
	Write-Host $text
	$result = if ($passed) { "AS EXPECTED: $expected" } else { "NOT AS EXPECTED: expected: $expected" }
	"RESULT windows case=$case $result (exit code $exit)" | Tee-Object -FilePath results/windows-results.txt -Append
	if (-not $passed) { $failed = $true }
}

if ($failed) { exit 1 }
