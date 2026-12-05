param([string]$RepositoryRoot,[string]$SelectionPacket,[string]$FixtureCliPath,[string]$ResourceRoot,[string]$OutputRoot)
$ErrorActionPreference='Stop';[void][IO.Directory]::CreateDirectory($OutputRoot);[void][IO.Directory]::CreateDirectory($ResourceRoot)
$checks=[Collections.Generic.List[object]]::new();$facts=[Collections.Generic.List[object]]::new()
function Need($v,$m){if(!$v){throw $m}}
function Check($id,[scriptblock]$body){try{& $body|Out-Null;$checks.Add(@{Id=$id;Pass=$true})}catch{$checks.Add(@{Id=$id;Pass=$false;Error=$_.Exception.ToString();Stack=$_.ScriptStackTrace})};$checks|ConvertTo-Json -Depth 20|Set-Content -LiteralPath "$OutputRoot/checks.json"}
function Fact($id,$r){$facts.Add(@{Id=$id;Failure=$r.Failure();HasResult=$r.HasResult();ResultType=$(if($r.HasResult() -and $null -ne $r.GetResult()){$r.GetResult().GetType().FullName}else{$null});Critical=@($r.Entries|Where-Object {$_.Level -eq 'Critical'}|ForEach-Object Message)});$facts|ConvertTo-Json -Depth 15|Set-Content -LiteralPath "$OutputRoot/observations.json"}
$s=Get-Content -LiteralPath $SelectionPacket -Raw|ConvertFrom-Json -Depth 100;. (Join-Path $s.Foundation.Root 'Bootstrap/STFoundationSelection.ps1');$selection=Read-STSelectionPacket $SelectionPacket ((Get-FileHash -LiteralPath $SelectionPacket).Hash);$env:ST_FOUNDATION_MANIFEST=$selection.Foundation.Manifest;$env:ST_FOUNDATION_SELECTION_PACKET=$SelectionPacket;$env:ST_FOUNDATION_SELECTION_SHA256=(Get-FileHash -LiteralPath $SelectionPacket).Hash;$env:PSModulePath=Get-STSelectedDiscoveryPath $selection;Import-STSelectedFoundation $selection;Assert-STFoundationSelection $selection -RequireLoaded
foreach($provider in 'OpenAI','AzureFoundry','CodexCLI'){Import-Module -Name "$RepositoryRoot/Src/Intelligence/$provider/PowerShell.CSharp/Intelligence_$provider.psd1" -Global -ErrorAction Stop}
$runtime=$null
Check 'Normal.NativeEnvironmentAndFormat' {
 $content=Join-Path $ResourceRoot 'content';[void][IO.Directory]::CreateDirectory($content)
 $definition=[pscustomobject]@{Name='FocusedNativeFormat';Config=[pscustomobject]@{ContentRootPath=$content;SupportParallelism=$false};Steps=@()}
 $foundation=Get-Module SovereignTrust.Foundation;$initialized=& $foundation {param($definition)Initialize-STEnvironment -Environment $definition|Select-Object -Last 1} $definition
 Fact 'Initialize' $initialized;Need (!$initialized.Failure() -and $initialized.HasResult()) 'Actual normal initializer';$script:runtime=$initialized.GetResult();Need ($script:runtime.CreationOwner -ceq 'NativeEnvironmentInitializer') 'Actual native creation owner'
 $family=$script:runtime.Conductor.GetFamily('Condenser');Need ($null -ne $family) 'Native mapped Condenser';$node=$family.Graph.Grid['FormatCondenser'];Need ($null -ne $node) 'Built-in Format registration';$format=$node.GetResult();Need ($format.GetType().FullName -ceq 'SovereignTrust.Foundation.Classes.Adapters.Condenser.FormatCondenser') 'Real native Format instance'
 $cmd=Get-Command SovereignTrust.Foundation\Invoke-CondenserAdapter;Need ($cmd.ModuleName -ceq 'SovereignTrust.Foundation' -and [IO.Path]::GetFullPath($cmd.ScriptBlock.File) -ieq [IO.Path]::GetFullPath((Join-Path $selection.Foundation.Root 'Wrappers/Adapters/Invoke-CondenserAdapter.ps1'))) 'Actual module-qualified exported wrapper'
}
function Wrapper($provider,[bool]$one){$root="$RepositoryRoot/Src/Intelligence/$provider/PowerShell.CSharp/Intelligence_$provider.psm1";$m=@(Get-Module -All|Where-Object {$_.Path -and [IO.Path]::GetFullPath($_.Path) -ieq [IO.Path]::GetFullPath($root)});Need ($m.Count -eq 1) 'Actual RootModule';return ,(&$m[0] {param($name,$one)$t=([Management.Automation.PSTypeName]$name).Type;if($one){[Activator]::CreateInstance($t,[object[]]@([pscustomobject]@{Marker='owned'}))}else{[Activator]::CreateInstance($t)}} "Intelligence_$provider" $one)}
foreach($provider in 'OpenAI','AzureFoundry','CodexCLI'){
 Check "$provider.DefaultFormatState" {
  Need ($null -ne $script:runtime) 'Normal runtime prerequisite'
  foreach($one in $false,$true){
   $o=Wrapper $provider $one
   $cfg=if($provider -eq 'CodexCLI'){@{}}elseif($provider -eq 'OpenAI'){@{ApiKind='OpenAIResponses';DefaultModelKey='default';Profiles=@(@{ModelKey='default';Model='fixture';MaxOutputTokens=256});Addresses=@('https://api.openai.com/v1/responses');Resource=@('synthetic')}}else{@{ApiKind='OpenAIResponses';DefaultModelKey='worker';Profiles=@(@{ModelKey='worker';Model='fixture';ReasoningEffort='medium'});Addresses=@('https://fixture.openai.azure.com/openai/v1/responses');Resource=@('synthetic')}}
   $constructed=$o.Construct($cfg);Fact "$provider.Construct.$one" $constructed;Need (!$constructed.Failure()) 'Source-supported Construct';Need ([object]::ReferenceEquals($o.Signal,$o.Native.Signal)) 'Construct Signal identity'
   if($provider -eq 'CodexCLI'){Need ($constructed.HasResult() -and [object]::ReferenceEquals($constructed.GetResult(),$o) -and [object]::ReferenceEquals($o.Native.Configuration,$cfg)) 'Source facade self/live configuration identity'}
   $marker=[object]::new();$item=[SignalGraph.Signal]::Start('Focused.Format.Item');$graph=$item.CreateGraph();$graph.RegisterResultAsSignal('Message',$marker)|Out-Null
   $plan=@{Path='*.#.Message.@';Format='Text'}
   $message=[SignalGraph.Signal]::Start('ExpectedFormatMessage',$item);$message.SetResult($marker)|Out-Null;$formatItem=[SignalGraph.Signal]::Start('ExpectedFormatItem',$item);$formatItem.SetJacket($message)|Out-Null;$formatItem.SetPointer($graph)|Out-Null
   $expected=SovereignTrust.Foundation\Invoke-CondenserAdapter -Slot Format -Activity Text -Signal $script:runtime.ConductionSignal -Plan $plan -ItemSignal $formatItem|Select-Object -Last 1
   Fact "$provider.FoundationFormat.$one" $expected;Need (!$expected.Failure() -and $expected.HasResult() -and [object]::ReferenceEquals($expected.GetResult(),$marker)) 'Actual public native Format return identity'
   $replacement=[SignalGraph.Signal]::Start('ForwardedPublicState');$o.Signal=$replacement
   $actual=$o.Invoke('AI','HandleMessage',$script:runtime.ConductionSignal,$plan,$item);Fact "$provider.DefaultFormat.$one" $actual
   Need (!$actual.Failure() -and $actual.HasResult() -and [object]::ReferenceEquals($actual.GetResult(),$marker)) 'Default module-qualified dispatch and returned identity';Need ([object]::ReferenceEquals($o.Native.Signal,$replacement) -and [object]::ReferenceEquals($item.GetPointer(),$graph)) 'Public state forwarding and graph identity'
   $plan.Format='Unsupported';$failed=$o.Invoke('AI','HandleMessage',$script:runtime.ConductionSignal,$plan,$item);Fact "$provider.InvalidFormat.$one" $failed;Need ($failed.Failure() -and !$failed.HasResult()) 'Actual Format failure propagation'
  }
 }
}
Check 'Codex.LiveConfigurationAndReimport' {
 $o=Wrapper CodexCLI $false;$cfg=@{};$s=$o.Construct($cfg);Need (!$s.Failure() -and [object]::ReferenceEquals($s.GetResult(),$o) -and [object]::ReferenceEquals($o.Native.Configuration,$cfg)) 'Empty config source identity'
 $workspace=Join-Path $ResourceRoot 'live-workspace';[void][IO.Directory]::CreateDirectory($workspace)
 $cfg.DefaultModelKey='fixture';$cfg.Profiles=@(@{ModelKey='fixture';Model='fixture';ReasoningEffort='medium'});$cfg.CodexCLI=@{ExecutablePath=$FixtureCliPath;Workspace=$workspace;AuthenticationMode='ApiKey';ApiKey='synthetic';TimeoutSeconds=2;MaxFinalBytes=4096}
 $item=[SignalGraph.Signal]::Start('Live.Item');$item.CreateGraph()|Out-Null
 $sent=$o.Invoke('AI','SendMessage',$script:runtime.ConductionSignal,@{Config=@{Prompt='live-config'}},$item);Fact 'Codex.LiveSend' $sent;Need (!$sent.Failure() -and $sent.HasResult() -and (($sent.GetResult()|ConvertFrom-Json).choices[0].message.content -ceq 'live-config')) 'Send uses mutated same config'
 $cfg.CodexCLI.TimeoutSeconds='2';$bad=$o.Invoke('AI','SendMessage',$script:runtime.ConductionSignal,@{Config=@{Prompt='must-not-exec'}},$item);Fact 'Codex.LiveTypedFailure' $bad;Need ($bad.Failure() -and !$bad.HasResult()) 'Current typed config failure';Need ([object]::ReferenceEquals($o.Native.Configuration,$cfg)) 'Live reference retained'
 $assembly=$o.Native.GetType().Assembly;Import-Module -Name "$RepositoryRoot/Src/Intelligence/CodexCLI/PowerShell.CSharp/Intelligence_CodexCLI.psd1" -Force -Global;Need ([object]::ReferenceEquals($assembly,('SovereignTrust.Adapters.Intelligence.CodexCLIAdapter'-as[type]).Assembly)) 'Repeated same assembly import allowed'
 foreach($dir in [IO.File]::ReadAllLines((Join-Path $workspace 'fixture-invocations.log'))){Need (![IO.Directory]::Exists($dir)) 'Owned CLI invocation cleanup'}
}
$origins=@([AppDomain]::CurrentDomain.GetAssemblies()|Where-Object {$_.GetName().Name -in @('SovereignTrust.Adapters','SovereignTrust.Foundation','SignalGraph')}|ForEach-Object {@{Identity=$_.FullName;Path=$_.Location;Sha256=(Get-FileHash -LiteralPath $_.Location).Hash;ALC=[Runtime.Loader.AssemblyLoadContext]::GetLoadContext($_).Name}})
$bad=@($checks|Where-Object {!$_.Pass}).Count;@{Pass=$checks.Count-$bad;Fail=$bad;Total=$checks.Count;Checks=$checks;Origins=$origins;ProviderCalls=0;Claim='Actual default built-in Format and public state; no provider dispatch or W6 conversion'}|ConvertTo-Json -Depth 25|Set-Content -LiteralPath "$OutputRoot/result.json";exit ([int]($bad -gt 0))