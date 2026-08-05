# 20x reliability gate for Phase 6 network acceptance.
# Prints a per-run PASS/FAIL line and dumps the FULL host/client output for any
# failing run. Summarizes pass/fail counts at the end.
$project = $PSScriptRoot
$pass = 0; $fail = 0
for ($i = 1; $i -le 20; $i++) {
	$out = & powershell -ExecutionPolicy Bypass -File (Join-Path $project "run_network_acceptance.ps1") 2>&1
	if ($out -match "ACCEPTANCE: PASS") {
		$pass++
		Write-Host ("RUN {0,2}: PASS" -f $i)
	} else {
		$fail++
		Write-Host ("RUN {0,2}: FAIL" -f $i)
		Write-Host "================ RUN $i FULL OUTPUT ================"
		Write-Host $out
		Write-Host "====================================================="
	}
}
Write-Host ("`n20x GATE RESULT: pass={0} fail={1}" -f $pass, $fail)
if ($fail -eq 0) { exit 0 } else { exit 1 }
