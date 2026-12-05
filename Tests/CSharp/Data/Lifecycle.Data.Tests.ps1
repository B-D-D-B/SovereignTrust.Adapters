param([Parameter(Mandatory)][string]$ActorReceiptRoot,[string]$Case,[string]$OutputRoot,[string]$FoundationSelectionPacket,[string]$ReceiptRoot,[string]$GuardManifest,[string]$AdapterPackageManifest,[Parameter(Mandatory)][string]$ExpectedGuardSha256)
$AdapterLayoutRepositoryRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../'))
$AdapterLayoutBuildRoot=if($env:ST_ADAPTER_LAYOUT_BUILD_ROOT){[IO.Path]::GetFullPath($env:ST_ADAPTER_LAYOUT_BUILD_ROOT)}else{Join-Path $AdapterLayoutRepositoryRoot '.artifacts/adapter-layout/Release'}
function Resolve-AdapterLayoutGuardPath([string]$path){if($path.StartsWith('Adapter:/')){return Join-Path $AdapterLayoutRepositoryRoot $path.Substring(9)};if($path.StartsWith('Foundation:/')){return Join-Path (Split-Path $AdapterLayoutRepositoryRoot -Parent) ('SovereignTrust.Foundation/'+$path.Substring(12))};throw ('Unbound guard path: '+$path)}
$ErrorActionPreference='Stop'
[void][IO.Directory]::CreateDirectory($OutputRoot)
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'));$run=[IO.Path]::GetFullPath($ReceiptRoot)
$rows=[Collections.Generic.List[object]]::new()
function Need([bool]$v,[string]$m){if(-not$v){throw $m}}
function Check([string]$id,[scriptblock]$b){try{&$b|Out-Null;$rows.Add(@{Id=$id;Pass=$true})}catch{Write-Host "FAIL $id $($_.Exception.Message)";$rows.Add(@{Id=$id;Pass=$false;Error=$_.Exception.ToString()})}}
Check 'Guard.ManifestMembership' {
 Need ((Get-FileHash -LiteralPath $GuardManifest).Hash-ceq$ExpectedGuardSha256) 'Exact Data guard manifest identity'
 $g=Get-Content -LiteralPath $GuardManifest -Raw|ConvertFrom-Json
 Need (@($g.Inputs).Count-eq237-and@($g.Coordination).Count-eq153) 'Both exact populated groups required'
 Need (@($g.Inputs.Path|Select-Object -Unique).Count-eq237-and@($g.Coordination.Path|Select-Object -Unique).Count-eq153) 'Unique exact pin membership'
}
Check 'SQL.rollback-uncertainty-cleanup-current-binary' {
 $r=Get-Content -LiteralPath "$run/roles/15-Sql.TransactionFailure/result.json" -Raw|ConvertFrom-Json
 Need ($r.Fail-eq0-and$r.Total-eq7) 'Required failure lifecycle checks incomplete'
 $entry=(Get-Content -LiteralPath $AdapterPackageManifest -Raw|ConvertFrom-Json).Adapters|Where-Object AssemblyName -ceq 'SovereignTrust.Adapters.Data.AzureSql';Need (@($r.Assemblies|Where-Object {$_.Identity-like'SovereignTrust.Adapters.Data.AzureSql,*'-and$_.Sha256-ceq$entry.Sha256}).Count-eq1) 'Current binary join'
}
Check 'ADX.cleanup-cancellation-current-binary' {
 $r=Get-Content -LiteralPath "$run/roles/09-Direct.Adx/result.json" -Raw|ConvertFrom-Json
 Need ($r.Fail-eq0-and@($r.Checks|Where-Object{$_.Id-ceq'CancellationUnknownNoRetryCleanup'-and$_.Pass}).Count-eq1) 'Transport cancellation/no-retry/cleanup proof incomplete'
}
Check 'Thin-RootModules-native-only' {
 foreach($family in @('AzureSql','AzureDataExplorer')){
  $root=Join-Path $repo "Src/Data/$family/PowerShell.CSharp/Data_$family.psm1"
  $text=Get-Content -LiteralPath $root -Raw;$tokens=$null;$errors=$null;$ast=[Management.Automation.Language.Parser]::ParseFile($root,[ref]$tokens,[ref]$errors)
  Need (@($errors|Where-Object { $_.ErrorId -ne 'TypeNotFound' }).Count-eq0) 'Facade parser errors'
  Need ($text-notmatch'Invoke-Expression|ScriptBlock\]::Create|ExecuteReader|ExecuteNonQuery|HttpClient\]::new|ConvertFrom-Csv|SqlConnection\]::new') 'PowerShell business/provider fallback found'
 }
}
Check 'Original-and-canonical-coordination-inputs-unchanged' {
 $pins=Get-Content -LiteralPath $GuardManifest -Raw|ConvertFrom-Json
 foreach($p in @($pins.Inputs)){Need ((Get-FileHash -LiteralPath (Resolve-AdapterLayoutGuardPath $p.Path)).Hash-ceq$p.Sha256-and(Get-Item -LiteralPath (Resolve-AdapterLayoutGuardPath $p.Path)).Length-eq$p.Length) ('Original/canonical input changed: '+$p.Path)}
}
Check 'Current-coordination-guards' {
 $guard=Get-Content -LiteralPath $GuardManifest -Raw|ConvertFrom-Json;foreach($pin in $guard.Coordination){Need ((Get-FileHash -LiteralPath (Resolve-AdapterLayoutGuardPath $pin.Path)).Hash-ceq$pin.Sha256-and(Get-Item -LiteralPath (Resolve-AdapterLayoutGuardPath $pin.Path)).Length-eq$pin.Length) 'Deliberate test coordination guard drift'}
}
Check 'Recorded-actors-and-child-processes-terminal' {
 $actorFiles=@(Get-ChildItem -LiteralPath $ActorReceiptRoot -Filter 'start.json' -Recurse)
 Need ($actorFiles.Count-gt0) 'Actual recorded actors required'
 $selfTicks=[Diagnostics.Process]::GetCurrentProcess().StartTime.ToUniversalTime().Ticks
 $priorCount=0
 foreach($f in $actorFiles){
  $start=Get-Content -LiteralPath $f.FullName -Raw|ConvertFrom-Json
  if($start.Pid-eq$PID-and$start.StartTicks-eq$selfTicks){continue}
  $terminalPath=Join-Path $f.DirectoryName 'terminal.json';Need (Test-Path -LiteralPath $terminalPath) 'Earlier owned actor terminal receipt required'
  $terminal=Get-Content -LiteralPath $terminalPath -Raw|ConvertFrom-Json
  Need ($terminal.Pid-eq$start.Pid-and$terminal.StartTicks-eq$start.StartTicks-and$terminal.HasExited) 'Exact observed process identity must have exited'
  $priorCount++
 }
 Need ($priorCount-gt0) 'Nonempty actual prior actor identities checked'
 foreach($f in Get-ChildItem -LiteralPath "$run/roles" -Filter 'child-start.json' -Recurse){$child=Get-Content -LiteralPath $f.FullName -Raw|ConvertFrom-Json;$live=Get-Process -Id $child.PID -ErrorAction SilentlyContinue;if($null-ne$live){Need ($live.HasExited-or($live.StartTime-and$live.StartTime.ToUniversalTime().Ticks-ne$child.StartTicks)) 'Owned child still active or identity unavailable'}}
}
$bad=@($rows|Where-Object{-not$_.Pass}).Count
@{Pass=$rows.Count-$bad;Fail=$bad;Total=$rows.Count;Checks=@($rows);ProviderEffects=0;HistoricalSourceSqlAndThinSqlFailuresRetained=$true;NoCleanupOfPriorRoots=$true}|ConvertTo-Json -Depth 10|Set-Content -LiteralPath (Join-Path $OutputRoot 'result.json') -Encoding utf8NoBOM
Write-Output ("DataLifecycle {0}/{1}/{2}"-f($rows.Count-$bad),$bad,$rows.Count)
if($bad){exit 1}
