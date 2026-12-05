param([Parameter(Mandatory)][ValidateSet('ColdSmoke','FixturePaths')][string]$Mode,[Parameter(Mandatory)][string]$RepositoryRoot,[Parameter(Mandatory)][string]$SelectionPacket,[string]$ExpectedNativeSha256,[Parameter(Mandatory)][string]$ResourceRoot,[Parameter(Mandatory)][string]$OutputRoot,[string]$AppConfigPath,[string]$AdapterPackageManifest)
$AdapterLayoutRepositoryRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../'))
$AdapterLayoutBuildRoot=if($env:ST_ADAPTER_LAYOUT_BUILD_ROOT){[IO.Path]::GetFullPath($env:ST_ADAPTER_LAYOUT_BUILD_ROOT)}else{Join-Path $AdapterLayoutRepositoryRoot '.artifacts/adapter-layout/Release'}
. ($AdapterLayoutRepositoryRoot+'/Tests/CSharp/Layout/AdapterSelection.ps1') -AdapterPackageManifest $AdapterPackageManifest
$ErrorActionPreference='Stop';$Output=[IO.Path]::GetFullPath($OutputRoot);$repo=[IO.Path]::GetFullPath($RepositoryRoot);$packet=[IO.Path]::GetFullPath($SelectionPacket);$resource=[IO.Path]::GetFullPath($ResourceRoot);$sourceRoot=Split-Path $repo -Parent
if(Test-Path -LiteralPath $resource){throw 'Fresh owned resource directory required'}
if(!$AppConfigPath){$AppConfigPath=Join-Path $PSScriptRoot 'Fixtures/STTestApp.AdapterLayout.json'}
[void][IO.Directory]::CreateDirectory($Output)
$checks=[Collections.Generic.List[object]]::new();$facts=[Collections.Generic.List[object]]::new();$runtime=$null
function Need($v,$m){if(!$v){throw $m}}
function Check($checkName,[scriptblock]$body){try{&$body|Out-Null;$checks.Add(@{Id=$checkName;Pass=$true})}catch{$checks.Add(@{Id=$checkName;Pass=$false;Error=$_.Exception.ToString();Stack=$_.ScriptStackTrace})};$checks|ConvertTo-Json -Depth 12|Set-Content "$Output/checks.json"}
function Fact($id,$r,$extra=@{}){$facts.Add(@{Id=$id;Failure=$r.Failure();HasResult=$r.HasResult();Type=if($null-ne$r.GetResult()){$r.GetResult().GetType().FullName}else{$null};Critical=@($r.Entries|Where-Object Level -eq Critical|ForEach-Object Message);Extra=$extra});$facts|ConvertTo-Json -Depth 15|Set-Content "$Output/observations.json"}
$s=Get-Content $packet -Raw|ConvertFrom-Json -Depth 100;. (Join-Path $s.Foundation.Root 'Bootstrap/STFoundationSelection.ps1');$selection=Read-STSelectionPacket $packet ((Get-FileHash $packet).Hash);$env:ST_FOUNDATION_MANIFEST=$selection.Foundation.Manifest;$env:ST_FOUNDATION_SELECTION_PACKET=$packet;$env:ST_FOUNDATION_SELECTION_SHA256=(Get-FileHash $packet).Hash;$env:PSModulePath=Get-STSelectedDiscoveryPath $selection;Import-STSelectedFoundation $selection;Assert-STFoundationSelection $selection -RequireLoaded
function global:Resolve-BearerToken{throw 'OFFLINE DENY auth'};function global:Invoke-RestMethod{throw 'OFFLINE DENY HTTP'};function global:Invoke-WebRequest{throw 'OFFLINE DENY HTTP'}
Check 'Public.FirstImports.OneCurrentFamily' {
  $declared=@($s.AdapterModules);Need ($declared.Count-eq13) 'Exactly13 selected adapter modules'
 $first=@($declared|Where-Object {$_.Kind-ceq'Storage'-and$_.Provider-ceq'LocalFileSystem'});Need ($first.Count-eq1) 'Storage-first public manifest'
 $ordered=@($first[0])+@($declared|Where-Object {!($_.Kind-ceq'Storage'-and$_.Provider-ceq'LocalFileSystem')})
 foreach($d in $ordered){$manifest=Join-Path $d.Root $d.EntryPoints[0];Import-Module $manifest -Global -ErrorAction Stop;$data=Import-PowerShellDataFile $manifest;$expected=[IO.Path]::GetFullPath((Join-Path $d.Root $data.RootModule));$m=@(Get-Module -All|Where-Object {$_.Path-and[IO.Path]::GetFullPath($_.Path)-ieq$expected});Need ($m.Count-eq1) 'Exact declared RootModule';$entry=Get-LayoutEntry $d.Kind $d.Provider;$asset=Join-Path $d.Root ('lib/'+$entry.AssemblyName+'.dll');Need ((Get-FileHash -LiteralPath $asset).Hash-ceq$entry.Sha256) 'Actual canonical module DLL';Assert-LayoutAdapter $d.Kind $d.Provider|Out-Null}
 $native=('SovereignTrust.Adapters.Lifecycle.SessionSTAdapter'-as[type]).Assembly;Assert-LayoutAdapter 'Session' 'ST'|Out-Null
 foreach($name in @('SovereignTrust.Adapters.Shared','SovereignTrust.Foundation','SignalGraph')+@($script:LayoutPackage.Adapters.AssemblyName)){$a=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object {$_.GetName().Name-ceq$name});Need ($a.Count-eq1-and[Runtime.Loader.AssemblyLoadContext]::GetLoadContext($a[0]).Name-ceq'Default') 'Single DefaultALC family'}
 foreach($type in @('SovereignTrust.Adapters.Storage.LocalFileSystemAdapter','SovereignTrust.Adapters.Data.AzureSqlAdapter','SovereignTrust.Adapters.Transport.StorageQueueAdapter','SovereignTrust.Adapters.Intelligence.CodexCLIAdapter')){Need ($null-ne($type-as[type])) 'Unchanged public old adapter API present'}
 Import-Module "$repo/Src/Session/ST/PowerShell.CSharp/Session_ST.psd1" -Force -Global;Need ([object]::ReferenceEquals($native,('SovereignTrust.Adapters.Lifecycle.SessionSTAdapter'-as[type]).Assembly)) 'Reimport same assembly identity'
}
if($Mode-ceq'FixturePaths'){
 Check 'Maintained.ParseAndPortablePaths' {
  foreach($name in @('Source.Lifecycle.Tests.ps1','Thin.Lifecycle.Tests.ps1','Metadata.Lifecycle.Tests.ps1','New-LifecycleTestSelection.ps1','Delivery.Lifecycle.Tests.ps1')){
   $path=Join-Path $PSScriptRoot $name;$tokens=$null;$errors=$null;$ast=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors);Need (!$errors.Count) 'Maintained parser'
   $text=[IO.File]::ReadAllText($path);$forbidden=@(('See'+'dRun'),('source-oracle'+'02'),('E3C'+'610947'),('C:'+'/GitHub'),('\.t'+'mp/ADAPT'),('^'+'\+'))-join'|';Need ($text-notmatch$forbidden) 'No private runtime binding'
   if($name-like'*Lifecycle.Tests.ps1'-and$name-cne'Delivery.Lifecycle.Tests.ps1'){
    $fn=@($ast.FindAll({param($n)$n-is[Management.Automation.Language.FunctionDefinitionAst]-and$n.Name-ceq'Check'},$false));Need ($fn.Count-eq1-and$fn[0].Parameters[0].Name.VariablePath.UserPath-ceq'checkName') 'Check label isolated'
   }
  }
  $meta=[IO.File]::ReadAllText("$PSScriptRoot/Metadata.Lifecycle.Tests.ps1");Need ($meta.Contains("Path=`$path")-and$meta.Contains('NoLiteralIndexedProperty')-and$meta.Contains('IndexedElementSame')) 'Actual case path/indexed assertions retained'
 }
 Check 'SourceOracle.ExactConsumedClosure' {
  $map=Get-Content "$PSScriptRoot/SourceOracle.map.json" -Raw|ConvertFrom-Json -Depth 60;Need (@($map).Count-eq8) 'Eight oracle members'
  foreach($f in $map){$path=Join-Path $PSScriptRoot $f.TargetPath;Need ((Get-FileHash -LiteralPath $path).Hash-ceq$f.Sha256-and(Get-Item -LiteralPath $path).Length-eq$f.Length) 'Exact oracle bytes';$tokens=$null;$errors=$null;[void][Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors);Need (!$errors.Count) 'Oracle parser'}
  $session=[IO.File]::ReadAllText("$PSScriptRoot/source-oracle/Session/Session_ST.psm1");Need ($session.Contains('SovereignTrust.Foundation.Classes.Adapters.MappedSessionAdapter')) 'Source typed native constructor'
  $thin=[IO.File]::ReadAllText("$PSScriptRoot/Thin.Lifecycle.Tests.ps1");Need ($thin.Contains('Select-Object -Last 1')) 'Actual caller Last1 retained'
 }
 Check 'CompiledFixture.CurrentReferencesAndPreload' {
  $bin=Join-Path $AdapterLayoutBuildRoot 'Lifecycle.Tests/bin';foreach($entry in $script:LayoutPackage.Adapters){$dll=Join-Path $bin ($entry.AssemblyName+'.dll');if(Test-Path -LiteralPath $dll){Need ((Get-FileHash -LiteralPath $dll).Hash-ceq$entry.Sha256) 'Current split test native runtime'}}
  $logging="$repo/Dependencies/AdapterLayout/Foundation.Native/Microsoft.Extensions.Logging.Abstractions.dll";Need ((Get-FileHash $logging).Hash-ceq'F8422575F5591B25A70F4D32A606C0997FE3B0D0348A814CE6E51547B5446DA6') 'Same accepted Logging'
  $deps=[IO.File]::ReadAllText("$bin/Lifecycle.Tests.deps.json");Need ($deps.Contains('Microsoft.Extensions.Logging.Abstractions/9.0.0.0')) 'Logging declared in deps'
  Add-Type -Path "$bin/Lifecycle.Tests.dll" -ErrorAction Stop;$a=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object {$_.GetName().Name-ceq'Lifecycle.Tests'});Need ($a.Count-eq1-and$null-ne$a[0].GetType('Program').GetMethod('Main',[Reflection.BindingFlags]'Static,NonPublic')) 'Existing compiled entry loads, never invoked'
 }
 Check 'Reporter.FalseRetainedAndNonzeroCriterion' {
  $proof=&{$checks=[Collections.Generic.List[object]]::new();Check 'Deliberate.True' {Need $true 'true'};Check 'Deliberate.False' {Need $false 'deliberate no-effect reporter control'};$checks.ToArray()}
  $proof|ConvertTo-Json -Depth 12|Set-Content "$Output/reporter-control.json";Need (@($proof).Count-eq2-and@($proof|Where-Object {!$_.Pass}).Count-eq1) 'Caught false retained'
  $failed=@($proof|Where-Object {!$_.Pass}).Count;Need ([int]($failed-gt0)-eq1) 'Existing nonzero exit criterion'
 }
 $origins=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object {($_.GetName().Name-like'SovereignTrust.Adapters.*'-or$_.GetName().Name-in@('SovereignTrust.Foundation','SignalGraph'))}|ForEach-Object{@{Identity=$_.FullName;Path=$_.Location;Sha256=(Get-FileHash $_.Location).Hash;ALC=[Runtime.Loader.AssemblyLoadContext]::GetLoadContext($_).Name}})
 $bad=@($checks|Where-Object {!$_.Pass}).Count;@{Mode=$Mode;Pass=$checks.Count-$bad;Fail=$bad;Total=$checks.Count;Checks=$checks;Origins=$origins;ProviderCalls=0;BusinessRun=$false}|ConvertTo-Json -Depth 20|Set-Content "$Output/result.json";exit ([int]($bad-gt0))
}
[void][IO.Directory]::CreateDirectory("$resource/config");[void][IO.Directory]::CreateDirectory("$resource/results");[void][IO.Directory]::CreateDirectory("$resource/modules")
$app=Get-Content -LiteralPath $AppConfigPath -Raw|ConvertFrom-Json -Depth 100;$agent=@($app.Agents|Where-Object Name -ceq 'st-test')[0];$role=@($agent.Roles|Where-Object Name -ceq 'STIntegrationTest')[0];$local=@($role.Adapters|Where-Object Name -ceq 'LocalContent');Need ($local.Count-eq1) 'Existing source-backed local content contract'
$conduction=@{Name='ST_Conduction_ST';VirtualPath='SovereignTrust.Adapters.Conduction.ST.ST.Persistent.Run';IsMapped=$true;SchemaVersion=2;Routes=@(@{Key='source';Address=$sourceRoot},@{Key='modules';Address="$resource/modules"})}
$session=@{Name='ST_Session_ST';VirtualPath='SovereignTrust.Adapters.Session.ST.ST.Persistent.RequestOrRegister';IsMapped=$true;Addresses=@($sourceRoot,"$resource/modules")}
@{SchemaVersion=$app.SchemaVersion;Agents=@(@{Name=$agent.Name;Roles=@(@{Name=$role.Name;Adapters=@($local[0],$conduction,$session)})})}|ConvertTo-Json -Depth 30|Set-Content "$resource/config/app.json"
[Environment]::SetEnvironmentVariable('STTestContentRoot',$resource,'Process')
@{Path=[IO.Path]::GetFullPath($AppConfigPath);Sha256=(Get-FileHash -LiteralPath $AppConfigPath).Hash;Length=(Get-Item -LiteralPath $AppConfigPath).Length}|ConvertTo-Json|Set-Content "$Output/consumer-inputs.json"
Check 'Normal.App.Fab.CurrentNativeRegistrations' {
 $definition=[pscustomobject]@{Name='W6NormalApp';Config=[pscustomobject]@{ContentRootPath=$resource;SupportParallelism=$false};Steps=@(
  [pscustomobject]@{Name='GetAdapters';Adapter='Storage.Content';Activity='Read';Container='config';Resource='app.json';Format='Json';Path='Agents.st-test.Roles.STIntegrationTest';Key='Adapters';HydrationPlan='@'},
  [pscustomobject]@{Name='GridAdapters';Adapter='Condenser.Conduit';Activity='Graph';Path='*.#.Adapters.@.Adapters';ExitAfterAdapter=$true;Key='Adapters'},
  [pscustomobject]@{Name='Process Grid';Adapter='Condenser.Conduit';Activity='Process';ForEachPath='*.#.Adapters.@';ExitAfterAdapter=$true;ForEachInTemplate='*.#.{0}';ForEachIn='Adapters';ForEachAdapter='Condenser.Fab';ForEachActivity='Invoke';SupportParallelism=$false})}
 $foundation=Get-Module SovereignTrust.Foundation;$initialized=&$foundation {param($d)Initialize-STEnvironment -Environment $d|Select-Object -Last 1} $definition;Fact Initialize $initialized;Need (!$initialized.Failure()-and$initialized.HasResult()) 'Actual normal app/Fab initializer';$script:runtime=$initialized.GetResult();Need ($runtime.CreationOwner-ceq'NativeEnvironmentInitializer') 'Native runtime creation owner'
 foreach($name in @('Conduction.ST','Session.ST')){$resolved=$runtime.Conductor.Resolve($name);Fact "Resolve:$name" $resolved;Need (!$resolved.Failure()-and$resolved.HasResult()) 'Actual app registration resolves';$instance=$runtime.Conductor.GetRegistration($name).Instance;$parts=$name.Split('.');$entry=Get-LayoutEntry $parts[0] $parts[1];Need ($null-ne$instance.Native-and$instance.Native.GetType().FullName-ceq$entry.ClrType-and[object]::ReferenceEquals($instance.Native.GetType().Assembly,($entry.ClrType-as[type]).Assembly)-and(Get-FileHash -LiteralPath $instance.Native.GetType().Assembly.Location).Hash-ceq$entry.Sha256) 'Normal Fab produced actual thin/current native instance'}
}
Check 'Actual.Mapped.Session.ExactLiveJacket' {
 Need ($null-ne$runtime) 'Normal app prerequisite';$item=[SignalGraph.Signal]::Start('Session.Delivery',$runtime.ConductionSignal);$opaque=[object]::new();$null=$item.SetJacket($opaque)
 $first=SovereignTrust.Foundation\Invoke-MappedAdapter -Adapter Session.ST -Activity RequestOrRegister -Signal $runtime.ConductionSignal -Plan @{Name='Register';Path='%.@.DeliverySession'} -ItemSignal $item|Select-Object -Last 1
 Fact 'Actual.Session.First' $first @{Same=[object]::ReferenceEquals($first.GetResult(),$opaque)}
 Need (!$first.Failure()-and$first.HasResult()-and[object]::ReferenceEquals($first.GetResult(),$opaque)) 'Actual default mapped Session live reference'
 $leaf=$runtime.Conductor.GetRegistration('Session.ST').Instance;Need ([object]::ReferenceEquals($leaf.Signal.GetJacketResult().DeliverySession,$opaque)) 'Exact stored reference'
}
Check 'Conduction.TinyPublicABI' {
 $path=[IO.Path]::GetFullPath("$repo/Src/Conduction/ST/PowerShell.CSharp/Conduction_ST.psm1");$m=@(Get-Module -All|Where-Object {$_.Path-and[IO.Path]::GetFullPath($_.Path)-ieq$path});Need ($m.Count-eq1) 'Exact root module'
 $adapter=&$m[0] {Resolve-Conduction_ST};$cfg=@{};$built=$adapter.Construct($cfg)
 Need (!$built.Failure()-and!$built.HasResult()-and[object]::ReferenceEquals($adapter.Signal.GetJacketResult(),$cfg)) 'Public Construct retains config/noresult'
 $one=@($adapter.GetType().GetConstructors()|Where-Object {$_.GetParameters().Count-eq1});Need ($one.Count-eq1) 'One-object constructor'
 $invoke=@($adapter.GetType().GetMethods()|Where-Object {$_.Name-ceq'Invoke'-and$_.GetParameters().Count-eq5});Need ($invoke.Count-eq1) 'Public five-argument Invoke ABI'
}
$origins=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object {($_.GetName().Name-like'SovereignTrust.Adapters.*'-or$_.GetName().Name-in@('SovereignTrust.Foundation','SignalGraph'))}|ForEach-Object{@{Identity=$_.FullName;Path=$_.Location;Sha256=(Get-FileHash $_.Location).Hash;ALC=[Runtime.Loader.AssemblyLoadContext]::GetLoadContext($_).Name}})
$files=@(Get-ChildItem $resource -File -Recurse|ForEach-Object{@{Path=$_.FullName;Sha256=(Get-FileHash $_.FullName).Hash;Length=$_.Length}});$bad=@($checks|Where-Object {!$_.Pass}).Count
@{Pass=$checks.Count-$bad;Fail=$bad;Total=$checks.Count;Checks=$checks;Facts=$facts;Origins=$origins;ProviderCalls=0;OwnedRoot=$resource;Files=$files;Cleanup='Retained exact owned app/results for freeze; no unknown resource cleanup';Limitations=@('No P10 parallel or provider telemetry','No generic Session coverage inferred from unrelated Plan lifecycle JSON','Explicit selected native Foundation prerequisite retained')}|ConvertTo-Json -Depth 25|Set-Content "$Output/result.json";exit ([int]($bad-gt0))
