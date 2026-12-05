param([Parameter(Mandatory)][string]$FoundationSelectionPacket)
$ErrorActionPreference='Stop'
$packet=[IO.Path]::GetFullPath($FoundationSelectionPacket)
$s=Get-Content -LiteralPath $packet -Raw|ConvertFrom-Json -Depth 100
. (Join-Path $s.Foundation.Root 'Bootstrap/STFoundationSelection.ps1')
$selection=Read-STSelectionPacket $packet ((Get-FileHash -LiteralPath $packet).Hash)
$env:ST_FOUNDATION_MANIFEST=$selection.Foundation.Manifest
$env:ST_FOUNDATION_SELECTION_PACKET=$packet
$env:ST_FOUNDATION_SELECTION_SHA256=(Get-FileHash -LiteralPath $packet).Hash
$env:PSModulePath=Get-STSelectedDiscoveryPath $selection
Import-STSelectedFoundation $selection
Assert-STFoundationSelection $selection -RequireLoaded
function global:Resolve-BearerToken {throw 'OFFLINE DENY: authentication outside selected fixture seam'}
function global:Invoke-MappedAdapter {throw 'OFFLINE DENY: mapped provider outside selected fixture seam'}