$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace($env:ST_FOUNDATION_MANIFEST)){throw 'ST_NATIVE_ADAPTER: explicit native Foundation selection required'}
$stFoundationRoot=Split-Path $env:ST_FOUNDATION_MANIFEST
if((Split-Path $stFoundationRoot -Leaf) -cne 'PowerShell.CSharp'){throw 'ST_NATIVE_ADAPTER: copied Foundation required'}
. (Join-Path $stFoundationRoot 'Bootstrap/STFoundationSelection.ps1')
$stSelection=Read-STSelectionPacket $env:ST_FOUNDATION_SELECTION_PACKET $env:ST_FOUNDATION_SELECTION_SHA256
$stLoaded=@(Get-Module -All SovereignTrust.Foundation)
if($stLoaded.Count -eq 0){Import-STSelectedFoundation $stSelection}
else{
    # Read-STSelectionPacket already verified every byte and each loaded origin/ALC.
    # Only presence remains: avoid repeating the same full closure scan at startup.
    if($stLoaded.Count -ne 1){throw 'ST_NATIVE_ADAPTER: Foundation module count'}
    $stAssemblies=@($stSelection.SignalGraph.Dependencies)+@($stSelection.SignalGraph.Assembly)+@($stSelection.Foundation.NativeCore)
    foreach($stEntry in $stAssemblies){if(@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object FullName -CEQ $stEntry.Identity).Count -ne 1){throw 'ST_NATIVE_ADAPTER: selected dependency is not preloaded'}}
}
