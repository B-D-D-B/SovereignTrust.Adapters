param([ValidateSet('Sql','Adx','LegacyCrossLane')][string]$Case,[string]$OutputRoot,[string]$FoundationSelectionPacket,[string]$ReceiptRoot,[string]$GuardManifest,[string]$AdapterPackageManifest)
$Lane='source'
. "$PSScriptRoot/Bootstrap.Data.Tests.ps1"
if($Case-eq'LegacyCrossLane'){
 $source=Import-Module (Join-Path $script:SourceOracleRoot 'AzureDataExplorer/PowerShell/Data_AzureDataExplorer.psd1') -Force -PassThru
 &$source {
  $script:MappedCalls=[Collections.Generic.List[object]]::new()
  function script:Invoke-MappedAdapter {
   param($Adapter,$Activity,$Signal,$Plan,$ItemSignal)
   $script:MappedCalls.Add(@{Adapter=$Adapter;Activity=$Activity;Plan=$Plan;Context=$Signal;Item=$ItemSignal})
   $result=[SignalGraph.Signal]::Start('SyntheticMapped');$null=$result.SetResult('{"ok":true}');return ,$result
  }
 }
 $graph=([SignalGraph.Graph]::Start('W3LegacyGraph',$null,$false)).GetResult()
 $context=[SignalGraph.Signal]::Start('Legacy.Context');$null=$context.SetPointer($graph)
 $item=[SignalGraph.Signal]::Start('Legacy.Item');$null=$item.SetPointer($graph)
 $jacket=[SignalGraph.Signal]::Start('Legacy.Item.Jacket');$null=$jacket.SetResult(@{MessageId='owned-message';PopReceipt='owned receipt'});$null=$item.SetJacket($jacket)
 $null=$graph.RegisterResultAsSignal('Content',@(@{Source='Default'}));$null=$graph.RegisterResultAsSignal('AlternateRows',@(@{Source='Alternate'}))
 $nativeCalls=[Collections.Generic.List[object]]::new()
 $callback={param($adapter,$activity,$conduction,$plan,$itemSignal)
  $nativeCalls.Add(@{Adapter=$adapter;Activity=$activity;Plan=$plan;Context=$conduction;Item=$itemSignal})
  $s=[SignalGraph.Signal]::Start('SyntheticMapped');$null=$s.SetResult('{"ok":true}');return ,$s
 }.GetNewClosure()-as('SovereignTrust.Adapters.Data.MappedDataInvocation'-as[type])
 $native=[SovereignTrust.Adapters.Data.AzureDataExplorerAdapter]::new($null,$null,$callback)
 $original=&$source {[Data_AzureDataExplorer]::new()}
 $config=@{Addresses=@('https://fixture.westus3.kusto.windows.net');Resource='db'}
 $null=$original.Construct($config);$null=$native.Construct($config)
 foreach($activity in @('WriteItem','WriteBatch')){
  Case ('Legacy.'+$activity) {
   $plan=@{Config=@{ADX=@{TableName='T';MappingName='M';ContentKey='AlternateRows'}}}
   $before=ConvertTo-Json -InputObject $plan -Compress -Depth 100
   $old=$original.Invoke('ADX',$activity,$context,$plan,$item)
   $current=$native.Invoke('ADX',$activity,$context,$plan,$item)
   Need ($old.Success()-eq$current.Success()-and$old.Failure()-eq$current.Failure()-and$old.HasResult()-eq$current.HasResult()) 'Source/native legacy flags or result presence differ'
   Need ((ConvertTo-Json -InputObject $plan -Compress -Depth 100)-ceq$before) 'Caller plan mutated'
   $sourceCalls=&$source {return ,$script:MappedCalls}
   Need ($sourceCalls.Count-eq$nativeCalls.Count-and$sourceCalls.Count-gt0) 'Dispatch cardinality'
   $a=$sourceCalls[$sourceCalls.Count-1];$b=$nativeCalls[$nativeCalls.Count-1]
   Need ($a.Adapter-ceq$b.Adapter-and$a.Activity-ceq$b.Activity-and[object]::ReferenceEquals($a.Context,$context)-and[object]::ReferenceEquals($b.Context,$context)-and[object]::ReferenceEquals($a.Item,$item)-and[object]::ReferenceEquals($b.Item,$item)) 'Request/context identity'
   $sourcePlan=ConvertTo-Json -InputObject $a.Plan -Compress -Depth 100
   $nativePlan=ConvertTo-Json -InputObject $b.Plan -Compress -Depth 100
   # Both exact plans remain available for strict final object-order-only comparison.
   if($activity-eq'WriteItem'){Need ($a.Activity-ceq'Get'-and$a.Plan.Config.Method-ceq'Post'-and$b.Plan.Config.Method-ceq'Post'-and$a.Plan.Config.Body-ceq$b.Plan.Config.Body-and$a.Plan.Config.Body-match'Alternate'-and-not$old.HasResult()) 'Literal Get/Post/no-result changed'}
   else{Need ($a.Activity-ceq'Delete'-and$a.Plan.QueryString-ceq$b.Plan.QueryString-and$a.Plan.Uri-ceq$b.Plan.Uri) 'Literal queue-shaped Delete changed'}
   $script:Observed[$activity]=@{Source=Snapshot $old;Native=Snapshot $current;SourcePlan=$sourcePlan;NativePlan=$nativePlan;Activity=$a.Activity}
  }
 }
 Case 'Legacy.reject-flat-selection-before-dispatch' {
  $before=$nativeCalls.Count;$a=$original.Invoke('ADX','WriteItem',$context,@{Config=@{TableName='flat';ADX=@{TableName='T';MappingName='M'}}},$item);$b=$native.Invoke('ADX','WriteItem',$context,@{Config=@{TableName='flat';ADX=@{TableName='T';MappingName='M'}}},$item)
  Need ($a.Failure()-and$b.Failure()-and$nativeCalls.Count-eq$before)
 }
 Finish 'legacy-source-native'
 $receipt=Get-Content -LiteralPath (Join-Path $OutputRoot 'result.json') -Raw|ConvertFrom-Json
 if($receipt.Fail){exit 1}
 exit 0
}
. "$PSScriptRoot/Thin.Data.Tests.ps1" -Case $Case -OutputRoot $OutputRoot -SourceLane -FoundationSelectionPacket $FoundationSelectionPacket -ReceiptRoot $ReceiptRoot -GuardManifest $GuardManifest

$receipt=Get-Content -LiteralPath (Join-Path $OutputRoot 'result.json') -Raw|ConvertFrom-Json
if($receipt.Fail){exit 1}