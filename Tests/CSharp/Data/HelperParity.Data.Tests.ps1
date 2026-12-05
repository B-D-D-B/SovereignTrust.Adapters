param([string]$Case,[string]$OutputRoot,[string]$FoundationSelectionPacket,[string]$ReceiptRoot,[string]$GuardManifest)
$Lane='helper-pair';. "$PSScriptRoot/Bootstrap.Data.Tests.ps1"
[void][IO.Directory]::CreateDirectory($OutputRoot)
$sourceManifest=Join-Path $script:SourceOracleRoot 'AzureSql/PowerShell/Data_AzureSql.psd1'
$thinManifest=Join-Path $script:PrivateRepositoryRoot 'Src/Data/AzureSql/PowerShell.CSharp/Data_AzureSql.psd1'
function RootModule($manifest){$root=[IO.Path]::GetFullPath([IO.Path]::ChangeExtension($manifest,'.psm1'));$found=@(Import-Module $manifest -Force -PassThru|Where-Object{[IO.Path]::GetFullPath($_.Path)-ceq$root});Need ($found.Count-eq1) 'Exact helper root module cardinality';return $found[0]}
$source=RootModule $sourceManifest;$thin=RootModule $thinManifest
function Equal($a,$b){
 if($null-eq$a-or$null-eq$b){return $null-eq$a-and$null-eq$b}
 if($a-is[Collections.IDictionary]-and$b-is[Collections.IDictionary]){if($a.get_Count()-ne$b.get_Count()){return $false};$keys=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);foreach($k in $b.get_Keys()){$null=$keys.Add([string]$k)};foreach($k in $a.get_Keys()){if(-not$keys.Contains([string]$k)-or-not(Equal $a[$k] $b[$k])){return $false}};return $true}
 if($a-is[Collections.IList]-and$b-is[Collections.IList]){if($a.Count-ne$b.Count){return $false};for($i=0;$i-lt$a.Count;$i++){if(-not(Equal $a[$i] $b[$i])){return $false}};return $true}
 if($a.GetType()-ne$b.GetType()){return $false};if($a-is[string]){return [string]::Equals($a,$b,[StringComparison]::Ordinal)};return $a.Equals($b)
}
function Parsed($json){ConvertFrom-Json -InputObject $json -AsHashtable -Depth 100 -NoEnumerate}
function Table($name,$types,$values){$table=[Data.DataTable]::new($name);for($i=0;$i-lt$types.Count;$i++){$null=$table.Columns.Add(('C'+$i),$types[$i])};foreach($row in $values){$null=$table.Rows.Add([object[]]$row)};return ,$table}
$table=Table 'Named' @([int],[string]) @([object[]]@(7,'PUBLIC'),[object[]]@(8,[DBNull]::Value))
$empty=$table.Clone();$empty.TableName='Empty';$set=[Data.DataSet]::new();$null=$set.Tables.Add($table.Copy());$null=$set.Tables.Add($empty.Copy())
$scalarTable=Table 'Cells' @([string],[bool],[double],[char]) @([object[]]@('PUBLIC',$false,[double]1.25,[char]'P'))
$scalarCases=@(
 @{Id='Null';Value=$null},@{Id='String';Value='PUBLIC'},@{Id='Mixed';Value=[object[]]@('PUBLIC',[pscustomobject]@{Flag=$false},'OTHER')},
 @{Id='FirstNullLength';Value=[object[]]@([pscustomobject]@{Length=$null},'PUBLIC')},
 @{Id='DataTable';Value=$table},@{Id='EmptyDataTable';Value=$empty},@{Id='DataSet';Value=$set},@{Id='EmptyDataSet';Value=[Data.DataSet]::new()},@{Id='DataRow';Value=$table.Rows[0]},
 @{Id='DataRows';Value=[object[]]@($table.Rows[0],$table.Rows[1])},
 @{Id='ExplicitNullSet';Value=@{ResultSets=[object[]]@($null)}},@{Id='ExplicitNullRowsColumns';Value=@{ResultSets=@(@{Columns=$null;Rows=$null})}},
 @{Id='ExplicitStringRows';Value=@{ResultSets=@(@{Name='Rows';Rows=[object[]]@('PUBLIC')})}},
 @{Id='Guid';Value=[guid]'12345678-1234-1234-1234-123456789abc'},@{Id='DateTime';Value=[datetime]::new(2026,1,2,3,4,5,[DateTimeKind]::Utc)},
 @{Id='TimeSpan';Value=[TimeSpan]::FromSeconds(7)},@{Id='DateOnly';Value=[DateOnly]::new(2026,1,2)},@{Id='TimeOnly';Value=[TimeOnly]::new(3,4,5)},
 @{Id='Int';Value=7},@{Id='False';Value=$false},@{Id='Decimal';Value=[decimal]1.25},@{Id='SqlDecimal';Value=[Data.SqlTypes.SqlDecimal]::Parse('1.20')},
 @{Id='Char';Value=[char]'P'},@{Id='Double';Value=[double]1.25},@{Id='Single';Value=[single]1.25},@{Id='NaN';Value=[double]::NaN},@{Id='Infinity';Value=[double]::PositiveInfinity},
 @{Id='ScalarTableContrast';Value=$scalarTable},@{Id='EmptyRows';Value=@{ResultSets=@(@{Rows=@();Columns=@()})}},
 @{Id='DeleteZero';Operation='Delete';Value=0},@{Id='DeleteMinusOne';Operation='Delete';Value=-1},@{Id='DeleteFalse';Operation='Delete';Value=$false},
 @{Id='OperationCaseDefaultOutput';Operation='qUeRy';Value=$null;Affected=0;Output=@{Out=$false}},
 @{Id='ExplicitOverride';Value=@{RowsAffected=7;OutputParameters=@{Out=0};ResultSets=@()};Affected=9;Output=@{Other=1}},
 @{Id='Nested';Value=[object[]]@([pscustomobject]@{Null=$null;False=$false;Zero=0;Empty='';Array=[object[]]@(1,$null,$false);Nested=@{Value='PUBLIC'}})}
)
# Scalar values inside table cells stay on the ordinary SQL value path.
$values=@($null,[DBNull]::Value,[Data.SqlTypes.SqlString]::Null,$false,0,'',[char]'P',[byte[]]@(1,2,3),[datetime]::new(2026,1,2,3,4,5,[DateTimeKind]::Unspecified),[datetimeoffset]::new(2026,1,2,3,4,5,[timespan]::FromHours(2)),[decimal]1.20,[Data.SqlTypes.SqlDecimal]::Parse('12345678901234567890123456789012345678'),[long]9007199254740992,[uint64]9007199254740992,[Numerics.BigInteger]::Parse('9007199254740992'),[guid]'12345678-1234-1234-1234-123456789abc',[timespan]::FromSeconds(7),[DateOnly]::new(2026,1,2),[TimeOnly]::new(3,4,5),[double]::NaN,[double]::NegativeInfinity)
for($i=0;$i-lt$values.Count;$i++){$cell=[Data.DataTable]::new('Value');$null=$cell.Columns.Add('Value',[object]);$cellRow=[object[]]::new(1);$cellRow[0]=if($null-eq$values[$i]){[DBNull]::Value}else{$values[$i]};$null=$cell.Rows.Add($cellRow);$scalarCases+=@{Id=('TableValue'+$i);Value=$cell}}
$extended=[psobject]::AsPSObject([object]::new());Add-Member -InputObject $extended -NotePropertyName PublicNote -NotePropertyValue 7
$scalarCases+=@{Id='ExistingPSNoteProperty';Value=$extended}

$publicFixtureTypes=@'
using System;
using System.Reflection;
using System.Management.Automation;
public sealed class W3PlainGetterRow {
 private int count; private readonly bool fail;
 public W3PlainGetterRow(bool fail){this.fail=fail;}
 public object OwnedValue {get{count++;if(fail)throw new InvalidOperationException("OwnedClrGetterFailure");return count;}}
 public void Reset(){count=0;} public int ReadCount(){return count;}
}
public sealed class W3EnvelopeGetterRow {
 private int count;
 public object OwnedValue {get{count++;throw new TargetInvocationException(new InvalidOperationException("OwnedNestedEnvelope"));}}
 public void Reset(){count=0;} public int ReadCount(){return count;}
}
public sealed class W3ReadCounter {public int Count;}
public sealed class W3MethodEscape : MethodException {public W3MethodEscape():base("OwnedMethodEscape") {}}
public sealed class W3PropertyEscape : PropertyNotFoundException {public W3PropertyEscape():base("OwnedPropertyEscape") {}}
public sealed class W3EscapeProperty : PSPropertyInfo {
 private readonly Exception failure;private readonly W3ReadCounter counter;
 public W3EscapeProperty(string name,Exception failure,W3ReadCounter counter){SetMemberName(name);this.failure=failure;this.counter=counter;}
 public override object Value {get{counter.Count++;throw failure;}set{throw new NotSupportedException();}}
 public override bool IsGettable=>true;public override bool IsSettable=>false;
 public override string TypeNameOfValue=>typeof(object).FullName;
 public override PSMemberTypes MemberType=>PSMemberTypes.CodeProperty;
 public override PSMemberInfo Copy()=>new W3EscapeProperty(Name,failure,counter);
}

'@
$publicFixtureTypes|Set-Content -LiteralPath "$OutputRoot/public-fixture-types.cs" -Encoding utf8NoBOM
Add-Type -TypeDefinition $publicFixtureTypes -ReferencedAssemblies ([Management.Automation.PSObject].Assembly.Location)
# These cases use the same public getter fixture declarations as the completed
# source qualification. The maintained script embeds that declaration text.
$scalarCases+=@(
 @{Id='MissingDeclared';Value=@{}},@{Id='NullDeclared';Value=@{ResultSets=$null}},@{Id='TwoNullDeclared';Value=@{ResultSets=[object[]]@($null,$null)}},
 @{Id='NullThenRows';Value=@{ResultSets=[object[]]@($null,[pscustomobject]@{Id=7})}},
 @{Id='RowsNullRows';Value=@{ResultSets=[object[]]@([pscustomobject]@{Id=7},$null,[pscustomobject]@{Id=8})}},
 @{Id='PlainOrdinaryRow';Value=[object]::new()},@{Id='VersionRow';Value=[version]::new(1,2)}
)
foreach($rows in @(0,1,2)){
 $declaredTable=[Data.DataTable]::new('Declared');$null=$declaredTable.Columns.Add('Id',[int]);for($i=0;$i-lt$rows;$i++){$null=$declaredTable.Rows.Add(7+$i)}
 $scalarCases+=@{Id=('DirectTableDeclared'+$rows);Value=@{ResultSets=$declaredTable};ExpectedTable=$declaredTable;DeclaredMode='Direct'}
 $wrapper=[object[]]::new(1);$wrapper[0]=$declaredTable
 $scalarCases+=@{Id=('WrappedTableDeclared'+$rows);Value=@{ResultSets=$wrapper};ExpectedTable=$declaredTable;DeclaredMode='Wrapped'}
 $scalarCases+=@{Id=('TopLevelTable'+$rows);Value=$declaredTable;ExpectedTable=$declaredTable;DeclaredMode='Top'}
}
$nested=[object[]]::new(1);$nested[0]=[object[]]@([pscustomobject]@{Id=7},[pscustomobject]@{Id=8})
$scalarCases+=@{Id='NestedDeclaredRows';Value=@{ResultSets=$nested}}
$unsupported=[Data.DataTable]::new('UnsupportedCell');$null=$unsupported.Columns.Add('Value',[object]);$cellRow=[object[]]::new(1);$cellRow[0]=[version]::new(1,2);$null=$unsupported.Rows.Add($cellRow)
$scalarCases+=@{Id='UnsupportedOrdinaryCell';Value=$unsupported;ExpectedFailure=$true}
function CellShape($value){
 if($null-eq$value){return @{Type=$null;Value=$null}}
 $type=$value.GetType().FullName
 $text=if($value-is[byte[]]){[Convert]::ToBase64String($value)}elseif($value-is[datetime]){$value.ToString('o',[Globalization.CultureInfo]::InvariantCulture)+'|'+$value.Kind}elseif($value-is[IFormattable]){[string]::Format([Globalization.CultureInfo]::InvariantCulture,'{0}',[object]$value)}else{$value.ToString()}
 return @{Type=$type;Value=$text}
}
function TableShape([Data.DataTable]$value){
 $columns=@($value.Columns|ForEach-Object{@{Name=$_.ColumnName;Ordinal=$_.Ordinal;Type=$_.DataType.FullName;AllowDBNull=$_.AllowDBNull;Unique=$_.Unique;AutoIncrement=$_.AutoIncrement;MaxLength=$_.MaxLength;Expression=$_.Expression}})
 $rows=[Collections.Generic.List[object]]::new();foreach($row in $value.Rows){$cells=[Collections.Generic.List[object]]::new();foreach($column in $value.Columns){$cells.Add((CellShape $row[$column]))};$rows.Add(@{State=[string]$row.RowState;Cells=@($cells)})}
 return @{Name=$value.TableName;Namespace=$value.Namespace;CaseSensitive=$value.CaseSensitive;Locale=$value.Locale.Name;Columns=$columns;Rows=@($rows)}
}
function Tables($value){
 $result=[Collections.Generic.List[object]]::new()
 if($value-is[Data.DataTable]){$result.Add($value)}elseif($value-is[Data.DataSet]){foreach($table in $value.Tables){$result.Add($table)}}
 elseif($value-is[Collections.IDictionary]-and$value.Contains('ResultSets')){$declared=$value['ResultSets'];if($declared-is[Data.DataTable]){$result.Add($declared)}elseif($declared-is[Collections.IEnumerable]-and$declared-isnot[string]){foreach($item in $declared){if($item-is[Data.DataTable]){$result.Add($item)}}}}
 return ,$result
}
function InputGuard($sample){
 if($sample.DeclaredMode-eq'Direct'){Need ($sample.Value-is[hashtable]-and$sample.Value['ResultSets']-is[Data.DataTable]-and[object]::ReferenceEquals($sample.Value['ResultSets'],$sample.ExpectedTable)) 'Direct member type/reference guard'}
 elseif($sample.DeclaredMode-eq'Wrapped'){Need ($sample.Value-is[hashtable]-and$sample.Value['ResultSets']-is[object[]]-and$sample.Value['ResultSets'].Length-eq1-and[object]::ReferenceEquals($sample.Value['ResultSets'][0],$sample.ExpectedTable)) 'Wrapped member/cardinality/reference guard'}
 elseif($sample.DeclaredMode-eq'Top'){Need ($sample.Value-is[Data.DataTable]-and[object]::ReferenceEquals($sample.Value,$sample.ExpectedTable)) 'Top-level table/reference guard'}
}
function Lane([string]$mode,$sample){
 InputGuard $sample
 $inputBinding=@{TopLevelType=if($null-eq$sample.Value){$null}else{$sample.Value.GetType().FullName};DeclaredMode=$sample.DeclaredMode;HasDeclaredMember=$sample.Value-is[Collections.IDictionary]-and$sample.Value.Contains('ResultSets')}
 if($inputBinding.HasDeclaredMember){$member=$sample.Value['ResultSets'];$inputBinding.MemberType=if($null-eq$member){$null}else{$member.GetType().FullName};$inputBinding.MemberLength=if($member-is[object[]]){$member.Length}else{$null};$inputBinding.OwnedTableReference=if($sample.DeclaredMode-eq'Direct'){[object]::ReferenceEquals($member,$sample.ExpectedTable)}elseif($sample.DeclaredMode-eq'Wrapped'){[object]::ReferenceEquals($member[0],$sample.ExpectedTable)}else{$null}}
 $inputBinding|ConvertTo-Json -Depth 12|Set-Content -LiteralPath "$OutputRoot/$($sample.Id).$mode.input.json" -Encoding utf8NoBOM
 $before=@();$held=@();foreach($table in (Tables $sample.Value)){
  # Assignment is an expression, never a DataTable-producing if/function pipe.
  $retained=$table.Copy();Need ($retained.GetType()-eq[Data.DataTable]) 'Retained table snapshot CLR type'
  $held+=,$retained;$before+=,(TableShape $table)
 }
 $operation=if($sample.Operation){$sample.Operation}else{'Query'};$json=$null;$caught=$null;$prior=$ErrorActionPreference;$errorBefore=$Error.Count
 if($sample.Reset){&$sample.Reset}
 try{
  if($sample.Preference){$ErrorActionPreference=$sample.Preference}
  if($mode-eq'Source'){$json=&$source {param($o,$v,$a,$p)ConvertTo-AzureSqlJsonResult -Operation $o -Value $v -DefaultRowsAffected $a -OutputParameters $p} $operation $sample.Value $sample.Affected $sample.Output}
  elseif($mode-eq'Native'){$json=[SovereignTrust.Adapters.Data.AzureSqlJsonResult]::Convert($operation,$sample.Value,$sample.Affected,$sample.Output)}
  else{$json=&$thin {param($o,$v,$a,$p)ConvertTo-AzureSqlJsonResult -Operation $o -Value $v -DefaultRowsAffected $a -OutputParameters $p} $operation $sample.Value $sample.Affected $sample.Output}
 }catch{$caught=$_.Exception}finally{$ErrorActionPreference=$prior}
 $types=@();$same=$false;$e=$caught;$depth=0;while($null-ne$e-and$depth-lt12){$types+=$e.GetType().FullName;if([object]::ReferenceEquals($e,$sample.OwnedException)){$same=$true};$e=$e.InnerException;$depth++}
 $after=@();foreach($table in (Tables $sample.Value)){$after+=,(TableShape $table)}
 $result=@{Mode=$mode;Completed=$null-eq$caught;Json=$json;ExceptionTypes=$types;OwnedExceptionReference=$same;ErrorCountDelta=$Error.Count-$errorBefore;Reads=if($sample.Reads){&$sample.Reads}else{$null};InputType=if($null-eq$sample.Value){$null}else{$sample.Value.GetType().FullName};DeclaredMode=$sample.DeclaredMode;Before=$before;After=$after;RetainedTableTypes=@($held|ForEach-Object{$_.GetType().FullName})}
 # Source output/error is durable before the native call; no lost prior lane.
 $result|ConvertTo-Json -Depth 70|Set-Content -LiteralPath "$OutputRoot/$($sample.Id).$mode.json" -Encoding utf8NoBOM
 return $result
}
$getters=@()
foreach($preference in @('Stop','Continue')){
 $counter=@{Calls=0};$row=[pscustomobject]@{};$getter={$counter.Calls++;throw [InvalidOperationException]::new('OwnedScriptGetterFailure')}.GetNewClosure();Add-Member -InputObject $row -MemberType ScriptProperty -Name OwnedValue -Value $getter
 $getters+=@{Id=('ScriptGetter'+$preference);Value=$row;Preference=$preference;Reset={$counter.Calls=0}.GetNewClosure();Reads={return $counter.Calls}.GetNewClosure();ExpectedReads=2;ExpectedGetterNull=$true}
}
foreach($sample in @(@{Id='ClrThrowGetter';Value=[W3PlainGetterRow]::new($true);ExpectedGetterNull=$true},@{Id='ClrChangingGetter';Value=[W3PlainGetterRow]::new($false);ExpectedSecondValue=$true},@{Id='NestedEnvelopeGetter';Value=[W3EnvelopeGetterRow]::new();ExpectedGetterNull=$true})){
 $row=$sample.Value;$sample.Reset={$row.Reset()}.GetNewClosure();$sample.Reads={return $row.ReadCount()}.GetNewClosure();$sample.ExpectedReads=2;$getters+=$sample
}
foreach($sample in @(@{Id='DerivedMethodEscape';Error=[W3MethodEscape]::new()},@{Id='DerivedPropertyEscape';Error=[W3PropertyEscape]::new()})){
 $counter=[W3ReadCounter]::new();$row=[psobject]::new();$row.PSObject.Properties.Add([W3EscapeProperty]::new('OwnedValue',$sample.Error,$counter))
 $getters+=@{Id=$sample.Id;Value=$row;OwnedException=$sample.Error;ExpectedFailure=$true;ExpectedReads=1;Reset={$counter.Count=0}.GetNewClosure();Reads={return $counter.Count}.GetNewClosure()}
}
$scalarCases+=$getters
if($Case-eq'SnapshotCorrection'){$scalarCases=@($scalarCases|Where-Object{$_.Id-cin@('TableValue6','UnsupportedOrdinaryCell')});Need ($scalarCases.Count-eq2) 'Exact two failed snapshot cases required'}
foreach($sample in $scalarCases){Case ('Helper.'+$sample.Id) {
 $a=Lane 'Source' $sample;$b=Lane 'Native' $sample;$c=Lane 'Thin' $sample
 $script:Observed[$sample.Id]=@{Source=$a;Native=$b;Thin=$c}
 foreach($outcome in @($a,$b,$c)){
  Need (Equal $outcome.Before $outcome.After) ('Table mutation/snapshot failure: '+$outcome.Mode)
  if($sample.ExpectedReads){Need ($outcome.Reads-eq$sample.ExpectedReads) ('Getter read-count mismatch: '+$outcome.Mode)}
  if($sample.ExpectedFailure){Need (-not$outcome.Completed) ('Expected source-supported failure absent: '+$outcome.Mode);if($sample.OwnedException){Need $outcome.OwnedExceptionReference ('Owned escape reference lost: '+$outcome.Mode)}}
  else{Need ($outcome.Completed-and$outcome.Json-is[string]) ('One successful JSON string required: '+$outcome.Mode)}
 }
 Need ($a.Completed-eq$b.Completed-and$a.Completed-eq$c.Completed) 'Return/error shape mismatch'
 if($a.Completed){Need (Equal (Parsed $a.Json) (Parsed $b.Json)) ('Source/native mismatch: '+$sample.Id);Need (Equal (Parsed $a.Json) (Parsed $c.Json)) ('Source/thin mismatch: '+$sample.Id)}
 if($sample.ExpectedGetterNull){$parsed=Parsed $a.Json;Need ($parsed.ResultSets[0].Rows[0].Contains('OwnedValue')-and$null-eq$parsed.ResultSets[0].Rows[0].OwnedValue) 'Actual source getter null-field expected'}
 if($sample.ExpectedSecondValue){Need ((Parsed $a.Json).ResultSets[0].Rows[0].OwnedValue-eq2) 'Getter second value expected'}
}}
if($Case-eq'All'){
Case 'Helper.PublicBindingAndNativeFamily' {
 $command=&$thin {Get-Command ConvertTo-AzureSqlJsonResult};Need ($command.Parameters.ContainsKey('DefaultRowsAffected')-and$command.Parameters['DefaultRowsAffected'].ParameterType-eq[Nullable[int]]) 'Public nullable signature'
 Need ([SovereignTrust.Adapters.Data.AzureSqlJsonResult].Assembly-eq[SovereignTrust.Adapters.Data.AzureSqlAdapter].Assembly) 'Single native adapter family'
 Need (@([SovereignTrust.Adapters.Data.AzureSqlJsonResult].Assembly.GetReferencedAssemblies()|Where-Object Name -eq 'System.Management.Automation').Count-eq0) 'No native SMA reference'
}
}
Finish 'helper-pair'
