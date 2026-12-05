function Assert-StorageSignalTypes {
 param([string]$Role,[object]$Blob,[object]$Vault,[object]$LocalModule)
 $expected=$script:Runtime.Context.GetType()
 $rows=[Collections.Generic.List[object]]::new();$failure=$null
 try {
  Need ($expected.FullName-ceq'SignalGraph.Signal'-and(Get-FileHash -LiteralPath $expected.Assembly.Location).Hash-ceq'6D65B703A6E1684C20420D23C09EACC29ACC259CADA35AD2457AD482072584A3') 'Actual expected native Signal family'
  foreach($entry in @(@{Name='Blob';Value=$Blob},@{Name='Vault';Value=$Vault})){
   if($null-eq$entry.Value){continue}
   $isType=$entry.Value -is [type];$type=if($isType){$entry.Value}else{$entry.Value.GetType()};$property=$type.GetProperty('Signal');$method=$type.GetMethod('Invoke');$return=$type.GetMethod('Construct').ReturnType
   $parameters=@($method.GetParameters());$value=if($isType){$null}else{$entry.Value.Signal}
   $rows.Add(@{Name=$entry.Name;FacadeType=$type.FullName;FacadeAssembly=$type.Assembly.FullName;DeclaredSignalType=$property.PropertyType.FullName;DeclaredSignalAssembly=$property.PropertyType.Assembly.FullName;ReturnType=$return.FullName;ReturnAssembly=$return.Assembly.FullName;ConductionParameter=$parameters[2].ParameterType.FullName;ItemParameter=$parameters[4].ParameterType.FullName;ActualSignalType=if($null-ne$value){$value.GetType().FullName}else{$null};ActualSignalAssembly=if($null-ne$value){$value.GetType().Assembly.FullName}else{$null}})
   Need ($property.PropertyType-eq$expected-and$return-eq$expected-and$method.ReturnType-eq$expected-and$parameters[2].ParameterType-eq$expected-and$parameters[4].ParameterType-eq$expected) ($entry.Name+' CLR Signal declaration/binding mismatch')
   if($null-ne$value){Need ($value.GetType()-eq$expected) ($entry.Name+' actual Signal value mismatch')}
  }
  if($null-ne$LocalModule){
   $localType=&$LocalModule {[Storage_LocalFileSystem]}
   foreach($name in @('Construct','ReadObjectAsJson','ReadObjectAsXml','DeleteFile','ListDirectoryObjects')){$method=$localType.GetMethod($name);$rows.Add(@{Name='Local.'+$name;FacadeType=$localType.FullName;ReturnType=$method.ReturnType.FullName;ReturnAssembly=$method.ReturnType.Assembly.FullName});Need ($method.ReturnType-eq$expected) ('Local CLR Signal return mismatch '+$name)}
  }
 }catch{$failure=$_.Exception.ToString();throw}
 finally{
  @{Role=$Role;Pass=$null-eq$failure;Error=$failure;Rows=@($rows);ExpectedType=$expected.FullName;ExpectedAssembly=$expected.Assembly.FullName;ExpectedPath=$expected.Assembly.Location;ExpectedSha256=(Get-FileHash -LiteralPath $expected.Assembly.Location).Hash;NoBusinessCaseBeforeProbe=$true}|ConvertTo-Json -Depth 20|Set-Content -LiteralPath (Join-Path $script:RunRoot ('receipts/types-'+$Role+'.json')) -Encoding utf8NoBOM
 }
}
