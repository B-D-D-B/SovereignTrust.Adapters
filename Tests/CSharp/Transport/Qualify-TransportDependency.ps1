param([string]$AdapterRepositoryRoot,[string]$OutputRoot)
$ErrorActionPreference='Stop';[void][IO.Directory]::CreateDirectory($OutputRoot)
$selection=Join-Path $OutputRoot 'native-selection.json'
& "$PSScriptRoot/New-TransportTestSelection.ps1" -AdapterRepositoryRoot $AdapterRepositoryRoot -OutputPath $selection|Out-Null
$entry=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'Dependency.Guard.ps1'))
& $entry -FoundationSelectionPacket $selection -ExpectedEntryPath $entry -ExpectedEntryHash (Get-FileHash -LiteralPath $entry).Hash -OutputRoot $OutputRoot
$result=Get-Content -LiteralPath (Join-Path $OutputRoot 'guard-result.json') -Raw|ConvertFrom-Json
if($result.Fail-ne0-or$result.Total-ne3){throw 'Actual exported guard result mandatory'}
[IO.File]::Copy((Join-Path $OutputRoot 'guard-result.json'),(Join-Path $OutputRoot 'result.json'),$false)