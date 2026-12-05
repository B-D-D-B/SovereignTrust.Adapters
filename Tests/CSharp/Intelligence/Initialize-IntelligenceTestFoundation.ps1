param([string]$SelectionPacket,[string]$OutputRoot,[string]$ResourceRoot)
$ErrorActionPreference='Stop';[void][IO.Directory]::CreateDirectory($OutputRoot);[void][IO.Directory]::CreateDirectory($ResourceRoot)
$global:W5bSourceChecks=[Collections.Generic.List[object]]::new();$global:W5bSourceFacts=[Collections.Generic.List[object]]::new();$script:SourceChecks=$global:W5bSourceChecks;$script:SourceFacts=$global:W5bSourceFacts
function global:Invoke-SourceAssert([bool]$Condition,[string]$Message){$global:W5bSourceChecks.Add(@{Id=$Message;Pass=$Condition});$global:W5bSourceChecks|ConvertTo-Json -Depth 15|Set-Content -LiteralPath "$global:W5bSourceOutput/checks.json" -Encoding utf8;if(!$Condition){throw $Message}}
function global:SourceFact([string]$Id,$Value){$global:W5bSourceFacts.Add(@{Id=$Id;Value=$Value});$global:W5bSourceFacts|ConvertTo-Json -Depth 20|Set-Content -LiteralPath "$global:W5bSourceOutput/observations.json" -Encoding utf8}
$global:W5bSourceOutput=$OutputRoot
$s=Get-Content -LiteralPath $SelectionPacket -Raw|ConvertFrom-Json -Depth 100;. (Join-Path $s.Foundation.Root 'Bootstrap/STFoundationSelection.ps1');$selection=Read-STSelectionPacket $SelectionPacket ((Get-FileHash -LiteralPath $SelectionPacket).Hash);$env:ST_FOUNDATION_MANIFEST=$selection.Foundation.Manifest;$env:ST_FOUNDATION_SELECTION_PACKET=$SelectionPacket;$env:ST_FOUNDATION_SELECTION_SHA256=(Get-FileHash -LiteralPath $SelectionPacket).Hash;$env:PSModulePath=Get-STSelectedDiscoveryPath $selection;Import-STSelectedFoundation $selection;Assert-STFoundationSelection $selection -RequireLoaded
function global:Resolve-BearerToken {throw 'OFFLINE DENY: authentication'}
function global:Invoke-WebRequest {throw 'OFFLINE DENY: unbound HTTP'}
function global:Invoke-RestMethod {throw 'OFFLINE DENY: unbound HTTP'}
function global:Invoke-MappedAdapter {throw 'OFFLINE DENY: unbound mapped call'}
function global:Invoke-CondenserAdapter {throw 'OFFLINE DENY: unbound condenser call'}
$env:TEMP=$ResourceRoot;$env:TMP=$ResourceRoot