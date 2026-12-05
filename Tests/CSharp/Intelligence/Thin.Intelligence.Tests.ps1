param([string]$Provider,[string]$RepositoryRoot,[string]$SelectionPacket,[string]$FixtureCliPath,[string]$ResourceRoot,[string]$OutputRoot)
$AdapterLayoutRepositoryRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../'))
$AdapterLayoutBuildRoot=if($env:ST_ADAPTER_LAYOUT_BUILD_ROOT){[IO.Path]::GetFullPath($env:ST_ADAPTER_LAYOUT_BUILD_ROOT)}else{Join-Path $AdapterLayoutRepositoryRoot '.artifacts/adapter-layout/Release'}
$ErrorActionPreference='Stop'
$s=Get-Content -LiteralPath $SelectionPacket -Raw|ConvertFrom-Json -Depth 100
. (Join-Path $s.Foundation.Root 'Bootstrap/STFoundationSelection.ps1')
$selection=Read-STSelectionPacket $SelectionPacket ((Get-FileHash -LiteralPath $SelectionPacket).Hash)
$env:ST_FOUNDATION_MANIFEST=$selection.Foundation.Manifest;$env:ST_FOUNDATION_SELECTION_PACKET=$SelectionPacket;$env:ST_FOUNDATION_SELECTION_SHA256=(Get-FileHash -LiteralPath $SelectionPacket).Hash
$env:PSModulePath=Get-STSelectedDiscoveryPath $selection
Import-STSelectedFoundation $selection
Assert-STFoundationSelection $selection -RequireLoaded
$manifest=Join-Path $RepositoryRoot "Src/Intelligence/$Provider/PowerShell.CSharp/Intelligence_$Provider.psd1"
Import-Module -Name $manifest -Global -ErrorAction Stop
Add-Type -Path (Join-Path $AdapterLayoutBuildRoot 'Intelligence.Tests/bin/Intelligence.Tests.dll')
$ctx=[IntelligenceFixtures.FixtureContext]::Create($Provider)
$rootModule=[IO.Path]::ChangeExtension($manifest,'.psm1')
$modules=@(Get-Module -All|Where-Object {$_.Path -and [IO.Path]::GetFullPath($_.Path) -ieq [IO.Path]::GetFullPath($rootModule)})
if($modules.Count -ne 1){throw 'Exact root module identity required'}
$wrapper=& $modules[0] {param($name,$native) $t=([Management.Automation.PSTypeName]$name).Type;[Activator]::CreateInstance($t,[object[]]@($null,$native))} "Intelligence_$Provider" $ctx.Native
$ctx.Owner=$wrapper
$ctx.Construct=[Func[object,SignalGraph.Signal]]{param($dictionary) $wrapper.Construct($dictionary)}.GetNewClosure()
$ctx.Invoke=[Func[string,string,SignalGraph.Signal,object,SignalGraph.Signal,SignalGraph.Signal]]{param($slot,$activity,$conduction,$plan,$item) $wrapper.Invoke($slot,$activity,$conduction,$plan,$item)}.GetNewClosure()
$exit=[IntelligenceFixtures.Cases]::Run($Provider,$OutputRoot,$FixtureCliPath,$ResourceRoot,$ctx)
exit $exit