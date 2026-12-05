param([ValidateSet('Sql','Adx','LegacyCrossLane')][string]$Case,[string]$OutputRoot,[switch]$SourceLane,[string]$FoundationSelectionPacket,[string]$ReceiptRoot,[string]$GuardManifest,[string]$AdapterPackageManifest)
if(-not$SourceLane){$Lane='thin';. "$PSScriptRoot/Bootstrap.Data.Tests.ps1"}
[void][IO.Directory]::CreateDirectory($OutputRoot)
$repo=$script:PrivateRepositoryRoot
$oracle=$script:SourceOracleRoot
if($Case-eq'Sql'){
 $manifest=if($SourceLane){Join-Path $oracle 'AzureSql/PowerShell/Data_AzureSql.psd1'}else{Join-Path $repo 'Src/Data/AzureSql/PowerShell.CSharp/Data_AzureSql.psd1'}
 $rootModule=[IO.Path]::GetFullPath([IO.Path]::ChangeExtension($manifest,'.psm1'))
 $modules=@(Import-Module $manifest -Force -PassThru)
 $selected=@($modules|Where-Object{[IO.Path]::GetFullPath($_.Path)-ceq$rootModule})
 Need ($selected.Count-eq1) 'Exactly one declared root ModuleInfo required'
 $module=$selected[0]
 $definition=&$module {[Data_AzureSql]}
 Case 'SQL.declared-native-Signal' {Need ($definition.GetMethod('Invoke').ReturnType-eq[SignalGraph.Signal])}
 if($SourceLane){&$module {function script:New-AzureSqlSession {param($Adapter) return $script:CurrentConnection}}}
 $caseInputs=@(
  @{Id='Write';Activity='Write';Config=@{Procedure='dbo.Ingest';Content=@(@{Id='1'});ColumnSchema=@{Id='int'};CommandTimeoutSeconds=12}},
  @{Id='Query';Activity='Query';Config=@{CommandText='select synthetic'}},
  @{Id='Delete';Activity='Delete';Config=@{CommandText='delete synthetic'}},
  @{Id='Admin';Activity='Admin';Config=@{CommandText="SELECT 1`nGO`nSELECT 2"}},
  @{Id='WriteNone';Activity='Write';Config=@{Procedure='dbo.Ingest';Content=@();TransactionMode='None'}},
  @{Id='WriteRollback';Activity='Write';Config=@{Procedure='dbo.Ingest';Content=@(@{Id=1})};Fault='ThrowExecute'},
  @{Id='CommitUncertain';Activity='Write';Config=@{Procedure='dbo.Ingest';Content=@()};Fault='ThrowCommit'},
  @{Id='CommittedCleanup';Activity='Admin';Config=@{CommandText='synthetic'};Fault='ThrowDispose'},
  @{Id='Csv';Activity='Write';Config=@{Procedure='dbo.Ingest';Content="Id,Name`n1,`"A,B`"";InputFormat='Csv';ColumnSchema=@{Id='int'}}},
  @{Id='NullRecords';Activity='Write';Config=@{Procedure='dbo.Ingest';Content=$null};Rejected=$true},
  @{Id='QueryNone';Activity='Query';Config=@{CommandText='synthetic';TransactionMode='None'};Rejected=$true}
 )
 foreach($caseInput in $caseInputs){
  Case ('SQL.'+$caseInput.Id) {
   $connection=[RecordingSqlConnection]::new();if($caseInput.Fault){$connection.($caseInput.Fault)=$true}
   if($SourceLane){&$module {param($c)$script:CurrentConnection=$c} $connection;$adapter=&$module {[Data_AzureSql]::new()}}
   else{$factory={param($builder) if($builder.DataSource-cne'reviewed.database.windows.net'-or$builder.InitialCatalog-cne'reviewed_db'){throw 'Unexpected synthetic SQL destination'};return ,$connection}.GetNewClosure() -as [Func[Microsoft.Data.SqlClient.SqlConnectionStringBuilder,Data.Common.DbConnection]];$adapter=&$module {param($f)[Data_AzureSql]::new($null,$f)} $factory}
   $constructConfig=[SqlCases]::Config
   if($SourceLane){
    $carrier=[pscustomobject][ordered]@{}
    foreach($key in $constructConfig.Keys){Add-Member -InputObject $carrier -NotePropertyName $key -NotePropertyValue $constructConfig[$key]}
    Need ([object]::ReferenceEquals($carrier.Addresses,$constructConfig['Addresses'])) 'Source carrier array identity'
    Need ($carrier.PSObject.Properties.Name.Count-eq$constructConfig.Count) 'Source carrier cardinality'
    $constructConfig=$carrier
   }
   $construct=$adapter.Construct($constructConfig);Need $construct.Success() 'Construct failed'
   $plan=@{Config=@{Sql=$caseInput.Config}};$before=ConvertTo-Json -InputObject $plan -Depth 100 -Compress
   $context=[SignalGraph.Signal]::Start('SQL.Context');$item=[SignalGraph.Signal]::Start('SQL.Item')
   $signal=$adapter.Invoke('SQL',$caseInput.Activity,$context,$plan,$item)
   $script:Observed[$caseInput.Id]=@{Signal=Snapshot $signal;Events=@($connection.Events);InputType=$constructConfig.GetType().FullName}
   Need ((ConvertTo-Json -InputObject $plan -Depth 100 -Compress)-ceq$before) 'Plan mutated'
   if($caseInput.Fault-or$caseInput.Rejected){Need $signal.Failure() 'Failure not retained'}else{Need ($signal.Success()-and$signal.HasResult()) 'Expected result'}
   if($caseInput.Rejected){Need ($connection.Events.Count-eq0) 'Rejected input reached connection'}
   if($caseInput.Fault){Need (([DataChecks]::Entries($signal))-notmatch'secret') 'Redaction failure'}
   if($caseInput.Id-eq'WriteRollback'){Need ($connection.Events.Contains('open')-and$connection.Events.Contains('begin')-and$connection.Events.Contains('execute reader')-and$connection.Events.Contains('rollback')-and$connection.Events.Contains('session dispose')-and$connection.Transaction.RolledBack) 'Rollback fault not reached'}
   if($caseInput.Id-eq'CommitUncertain'){Need ($connection.Events.Contains('commit')-and$connection.Events.Contains('rollback')-and-not$signal.HasResult()-and$connection.Events.Contains('session dispose')) 'Commit uncertainty not reached'}
   if($caseInput.Id-eq'CommittedCleanup'){Need ($connection.Transaction.Committed-and$connection.Events.Contains('commit')-and$connection.Events.Contains('session dispose')) 'Committed cleanup fault not reached'}
   $snapshot=Snapshot $signal
   # InvocationId is nondeterministic owner-produced proof: validate, then remove only for comparison.
   if($caseInput.Id-eq'WriteRollback'){$proof=$snapshot.Result|ConvertFrom-Json -AsHashtable;Need ($proof.Outcome-ceq'RolledBack'-and$proof.PayloadSha256.Length-eq64-and([guid]$proof.InvocationId)-ne[guid]::Empty);$proof.Remove('InvocationId');$snapshot.Result=$proof|ConvertTo-Json -Compress}
   $parameters=if($connection.Command){@($connection.Command.Parameters|ForEach-Object{@{Name=$_.ParameterName;SqlDbType=[string]$_.SqlDbType;Value=if($_.Value-is[DBNull]){$null}else{$_.Value};Size=$_.Size;Direction=[string]$_.Direction}})}else{@()}
   $script:Observed[$caseInput.Id]=@{Signal=$snapshot;Events=@($connection.Events);Command=if($connection.Command){@{Text=$connection.Command.CommandText;Type=[string]$connection.Command.CommandType;Timeout=$connection.Command.CommandTimeout;Parameters=$parameters}}else{$null}}
  }
 }
}elseif($Case-eq'Adx'){
 $manifest=if($SourceLane){Join-Path $oracle 'AzureDataExplorer/PowerShell/Data_AzureDataExplorer.psd1'}else{Join-Path $repo 'Src/Data/AzureDataExplorer/PowerShell.CSharp/Data_AzureDataExplorer.psd1'}
 $rootModule=[IO.Path]::GetFullPath([IO.Path]::ChangeExtension($manifest,'.psm1'))
 $modules=@(Import-Module $manifest -Force -PassThru)
 $selected=@($modules|Where-Object{[IO.Path]::GetFullPath($_.Path)-ceq$rootModule})
 Need ($selected.Count-eq1) 'Exactly one declared root ModuleInfo required'
 $module=$selected[0]
 $definition=&$module {[Data_AzureDataExplorer]}
 Case 'ADX.declared-native-Signal' {Need ($definition.GetMethod('Invoke').ReturnType-eq[SignalGraph.Signal])}
 $caseInputs=@(
  @{Id='Query';Activity='Query';Command='T | count'},@{Id='Write';Activity='Write';Command=".ingest inline into table T <|`na,7"},
  @{Id='Delete';Activity='Delete';Command='.delete table T records <| T | where Id == "a"'},@{Id='Admin';Activity='Admin';Command='.show tables'},
  @{Id='RejectQueryManagement';Activity='Query';Command='.show tables';Rejected=$true},
  @{Id='RejectWrite';Activity='Write';Command='.set table T <| print 1';Rejected=$true},
  @{Id='Malformed';Activity='Query';Command='T | count';Response='{}'},
  @{Id='HttpFailure';Activity='Query';Command='T | count';Status=403},
  @{Id='Cancelled';Activity='Delete';Command='.delete table T records <| T | where Id == "a"';Throw=$true}
 )
 foreach($caseInput in $caseInputs){Case ('ADX.'+$caseInput.Id) {
  $handler=[RecordingAdxHandler]::new();if($caseInput.Response){$handler.Response=$caseInput.Response};if($caseInput.Status){$handler.Status=$caseInput.Status};if($caseInput.Throw){$handler.Throw=$true}
  $counter=@{Tokens=0}
  if($SourceLane){&$module {
   param($handler,$counter)
   $script:Handler=$handler;$script:TokenCounter=$counter;$script:Calls=0;$script:Last=$null
   function script:Get-ADXAdminToken {param($Plan)$script:TokenCounter.Tokens++;return 'synthetic-token'}
   function script:Send-ADXAdminHttp {param($Uri,$Database,$Command,$Token,$RequestId)$script:Calls++;$script:Last=@{Uri=$Uri;Database=$Database;Command=$Command};if($script:Handler.Throw){throw [OperationCanceledException]::new('synthetic secret cancellation')};return @{StatusCode=[int]$script:Handler.Status;Content=$script:Handler.Response}}
  } $handler $counter;$adapter=&$module {[Data_AzureDataExplorer]::new()}}
  else{
   $bearer={param($p,$u)if($u-cne'https://api.kusto.windows.net'){throw 'Unexpected synthetic token audience'};$counter.Tokens++;$s=[SignalGraph.Signal]::Start('SyntheticToken');$null=$s.SetResult('synthetic-token');return ,$s}.GetNewClosure()-as('SovereignTrust.Adapters.Data.DataBearerResolver'-as[type])
   $factory={return ,$handler}.GetNewClosure()-as[Func[Net.Http.HttpMessageHandler]]
   $adapter=&$module {param($b,$f)[Data_AzureDataExplorer]::new($null,$b,$f,$null)} $bearer $factory
  }
  Need ($adapter.Construct([AdxCases]::Config).Success())
  $plan=@{Config=@{ADX=@{CommandText=$caseInput.Command}}};$before=ConvertTo-Json -InputObject $plan -Depth 100 -Compress
  $context=[SignalGraph.Signal]::Start('ADX.Context');$signal=$adapter.Invoke('ADX',$caseInput.Activity,$context,$plan,$context)
  Need ([object]::ReferenceEquals($signal.GetJacket(),$context)) 'Context identity changed'
  Need ((ConvertTo-Json -InputObject $plan -Depth 100 -Compress)-ceq$before) 'Plan mutated'
  $failed=$caseInput.Rejected-or$caseInput.Response-or$caseInput.Status-or$caseInput.Throw
  if($failed){Need ($signal.Failure()-and-not$signal.HasResult())}else{Need ($signal.Success()-and$signal.HasResult())}
  $calls=if($SourceLane){&$module {$script:Calls}}else{$handler.Calls}
  Need ($calls-eq$(if($caseInput.Rejected){0}else{1})-and$counter.Tokens-eq$(if($caseInput.Rejected){0}else{1})) 'Admission counts'
  if(-not$SourceLane-and-not$caseInput.Rejected){Need ($handler.Disposed-eq1) 'Transport cleanup'}
  $last=if($SourceLane){&$module {$script:Last}}elseif($handler.Calls){$body=$handler.Body|ConvertFrom-Json;@{Uri=$handler.Uri;Database=$body.db;Command=$body.csl}}else{$null}
  $script:Observed[$caseInput.Id]=@{Signal=Snapshot $signal;Tokens=$counter.Tokens;Calls=$calls;Request=$last}
 }}
}else{throw 'LegacyCrossLane is separately authored source-qualified role; not selected by modern fixtures.'}
Finish $Lane
