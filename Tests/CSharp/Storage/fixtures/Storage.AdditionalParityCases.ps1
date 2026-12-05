param([string]$Lane)
$script:LocalObject=&$script:LocalModule {[Storage_LocalFileSystem]::new()}
$additional=Join-Path $script:RunRoot ('fixtures/additional-'+$Lane)
[void][IO.Directory]::CreateDirectory($additional)
foreach($row in @(@{Name='empty';Text='[]';Has=$false;Kind='null'},@{Name='one';Text='[1]';Has=$true;Kind='long'},@{Name='many';Text='[1,2]';Has=$true;Kind='many'},@{Name='null';Text='null';Has=$false;Kind='null'},@{Name='singleton-null';Text='[null]';Has=$false;Kind='null'},@{Name='nested';Text='[[1]]';Has=$true;Kind='nested'},@{Name='mixed';Text='[[],[1],null]';Has=$true;Kind='mixed'})){
 Case ('Additional.Local.Class.JSON.'+$row.Name) {
  $name=$row.Name+'.json';[IO.File]::WriteAllText((Join-Path $additional $name),$row.Text)
  $s=$script:LocalObject.ReadObjectAsJson($additional,$name);Good $s
  $v=$s.GetResult($true);Need ($s.HasResult()-eq$row.Has) 'Source result presence'
  switch($row.Kind){
   null {Need ($null-eq$v) 'No result value'}
   long {Need ($v-is[long]-and$v-eq1) 'Singleton collapses to actual Int64'}
   many {Need ($v.GetType()-eq[object[]]-and$v.Length-eq2-and$v[0]-is[long]-and$v[1]-eq2) 'Multiple pipeline outputs form object[]'}
   nested {Need ($v.GetType()-eq[object[]]-and$v.Length-eq1-and$v[0]-is[long]) 'Only outer enumeration collapses, nested array boundary retained'}
   mixed {Need ($v.GetType()-eq[object[]]-and$v.Length-eq3-and$v[0]-is[object[]]-and$v[0].Length-eq0-and$v[1]-is[object[]]-and$v[1][0]-eq1-and$null-eq$v[2]) 'Mixed nested arrays/null unchanged'}
  }
  $script:Observed['Additional.Local.JSON.'+$row.Name]=@{HasResult=$s.HasResult();Type=if($null-eq$v){$null}else{$v.GetType().FullName};Value=$v}
 }
}
Case 'Additional.Local.actual-class-XML-delete-and-errors' {
 [IO.File]::WriteAllText((Join-Path $additional 'value.xml'),'<root>PUBLIC</root>');$x=$script:LocalObject.ReadObjectAsXml($additional,'value.xml');Good $x;Need ($x.GetResult($true)-is[xml]-and$x.GetResult($true).root-ceq'PUBLIC') 'Class XML actual value'
 [IO.File]::WriteAllText((Join-Path $additional 'malformed.json'),'{');Bad ($script:LocalObject.ReadObjectAsJson($additional,'malformed.json'));Bad ($script:LocalObject.ReadObjectAsXml($additional,'malformed.json'));Bad ($script:LocalObject.ReadObjectAsJson($additional,'absent.json'))
 Good ($script:LocalObject.DeleteFile($additional,'malformed.json'));Need (-not(Test-Path -LiteralPath (Join-Path $additional 'malformed.json'))) 'Actual class deletes owned file';Good ($script:LocalObject.DeleteFile($additional,'absent.json'))
}
$listing=Join-Path $additional 'list';[void][IO.Directory]::CreateDirectory($listing)
Case 'Additional.Local.actual-class-list-0-1-many' {
 $s=$script:LocalObject.ListDirectoryObjects($listing);Good $s;Need (-not$s.HasResult()) 'Empty source list has no result'
 [IO.File]::WriteAllText((Join-Path $listing 'visible-a.txt'),'PUBLIC');$s=$script:LocalObject.ListDirectoryObjects($listing);Good $s;Need ($s.GetResult($true)-is[string]-and$s.GetResult($true)-ceq'visible-a.txt') 'One result actual string'
 [IO.File]::WriteAllText((Join-Path $listing 'visible-b.txt'),'PUBLIC');$s=$script:LocalObject.ListDirectoryObjects($listing);Good $s;$v=$s.GetResult($true);Need ($v.GetType()-eq[object[]]-and$v.Length-eq2-and$v[0]-ceq'visible-a.txt'-and$v[1]-ceq'visible-b.txt') 'Many actual source object[] ordered values'
}
Case 'Additional.Local.actual-class-hidden-system-file-wildcard' {
 foreach($pair in @(@('hidden.txt',[IO.FileAttributes]::Hidden),@('system.txt',[IO.FileAttributes]::System),@('hidden-system.txt',([IO.FileAttributes]::Hidden-bor[IO.FileAttributes]::System)))){$p=Join-Path $listing $pair[0];[IO.File]::WriteAllText($p,'PUBLIC');[IO.File]::SetAttributes($p,$pair[1])}
 foreach($pair in @(@('hidden-dir',[IO.FileAttributes]::Hidden),@('system-dir',[IO.FileAttributes]::System))){$p=Join-Path $listing $pair[0];[void][IO.Directory]::CreateDirectory($p);[IO.File]::SetAttributes($p,([IO.FileAttributes]::Directory-bor$pair[1]))}
 $s=$script:LocalObject.ListDirectoryObjects($listing);Good $s;$names=$s.GetResult($true);Need (($names-join'|')-ceq'system-dir|system.txt|visible-a.txt|visible-b.txt') 'Source noForce excludes Hidden only, System-only visible, directories first'
 $script:Observed['Additional.Local.List.Attributes']=@{Type=$names.GetType().FullName;Names=$names}
 foreach($pattern in @('visible-*.txt','visible-?.txt','visible-[ab].txt')){$s=$script:LocalObject.ListDirectoryObjects((Join-Path $listing $pattern));Good $s;Need (($s.GetResult($true)-join'|')-ceq'visible-a.txt|visible-b.txt') ('Actual wildcard '+$pattern)}
 $s=$script:LocalObject.ListDirectoryObjects((Join-Path $listing 'visible-a.txt'));Good $s;Need ($s.GetResult($true)-is[string]-and$s.GetResult($true)-ceq'visible-a.txt') 'Existing file list success'
 [IO.File]::WriteAllText((Join-Path $listing '[literal].txt'),'PUBLIC');$s=$script:LocalObject.ListDirectoryObjects((Join-Path $listing '`[literal`].txt'));Good $s;Need ($s.GetResult($true)-ceq'[literal].txt') 'Backtick literal bracket path'
 Bad ($script:LocalObject.ListDirectoryObjects((Join-Path $listing 'absent-*.txt')));Bad ($script:LocalObject.ListDirectoryObjects((Join-Path $listing '[a')))
}
foreach($writeFails in @($false,$true)){
 Case ('Additional.Blob.SaveIfNew.'+$writeFails) {
  $script:Runtime.Rest.Calls.Clear();$script:SaveCall=0;$script:WriteFails=$writeFails
  $script:Runtime.Rest.Reply=[Func[object,object]]{param($p)$script:SaveCall++;if($script:SaveCall-eq1-or$script:WriteFails){return [SignalGraph.Signal]::Start('SyntheticMissingOrWriteFailure').LogMessage('Critical','PUBLIC missing/write failure')};return 'ok'}
  $config=[pscustomobject]@{VirtualPath='new.txt';Content=$false;SaveIfNew=$true};$plan=[pscustomobject]@{Config=$config};$before=$plan|ConvertTo-Json -Depth 40 -Compress
  $s=$script:Blob.Invoke('Test','Read',$script:Runtime.Context,$plan,$script:Runtime.Context)
  if($writeFails){Bad $s}else{Good $s;Need ($s.HasResult()-and$s.GetResult($true)-is[bool]-and-not$s.GetResult($true)) 'Default false recovered after successful write'}
  Need ($script:Runtime.Rest.Calls.Count-eq2-and$script:Runtime.Rest.Calls[0].Item2-ieq'Get'-and$script:Runtime.Rest.Calls[1].Item2-ieq'Put') 'Exactly Read followed by Write'
  Need (($plan|ConvertTo-Json -Depth 40 -Compress)-ceq$before) 'Original plan unchanged';Need ([object]::ReferenceEquals($plan.Config,$config)) 'Original Config reference unchanged';Need (-not[object]::ReferenceEquals($script:Runtime.Rest.Calls[1].Item4,$plan)) 'Follow-on request is derived plan';Need ($script:Runtime.Rest.Calls[1].Item4.Config.Body-ceq'False') 'Follow-on exact default content'
  $script:Runtime.AssertContexts();$script:Observed['Additional.Blob.SaveIfNew.'+$writeFails]=@{Success=$s.Success();Failure=$s.Failure();Calls=@($script:Runtime.Rest.Calls|ForEach-Object Item2);InputUnchanged=$true}
 }
}
Case 'Additional.Blob.SourthPath-singleton-content-priority' {
 $legacy=Join-Path $additional 'legacy.bin';[IO.File]::WriteAllBytes($legacy,[byte[]]@(1,0,255))
 foreach($config in @(@{VirtualPath='legacy.bin';SourthPath=$legacy},@{VirtualPath='legacy.bin';SourthPath=$legacy;SourcePath=$null},@{VirtualPath='legacy.bin';SourthPath=$legacy;Content=[object[]]@(1)})){
  $script:Runtime.Rest.Calls.Clear();$script:Runtime.Rest.Reply=[Func[object,object]]{param($p)return 'ok'};$before=$config|ConvertTo-Json -Depth 30 -Compress
  Good (InvokeCase $script:Blob Write $config);Need ($script:Runtime.Rest.Calls.Count-eq1) 'Exactly one write';$request=$script:Runtime.Rest.Calls[0].Item4.Config
  if($config.ContainsKey('Content')){Need ($request.SourcePath-ceq'provided content') 'Content priority over legacy path';$body=$request.Body|ConvertFrom-Json -NoEnumerate;Need ($body-is[object[]]-and$body.Length-eq1-and$body[0]-eq1) 'Singleton content remains serialized array'}else{Need ($request.SourcePath-ceq[IO.Path]::GetFullPath($legacy)) 'Legacy SourthPath fallback'}
  Need (($config|ConvertTo-Json -Depth 30 -Compress)-ceq$before) 'No input mutation';$script:Runtime.AssertContexts()
 }
}
foreach($family in @('Blob','Vault')){
 Case ('Additional.'+$family+'.List-backtick-case-invalid-null-ties') {
  $adapter=if($family-eq'Blob'){$script:Blob}else{$script:Vault}
  if($family-eq'Blob'){$script:ListPage='<EnumerationResults><Blobs><Blob><Name>Case/A</Name><Properties /></Blob><Blob><Name>case/a</Name><Properties /></Blob><Blob><Name>Case/star*name</Name><Properties><Content-Length>2</Content-Length></Properties></Blob></Blobs><NextMarker /></EnumerationResults>'}
  else{$script:ListPage=[pscustomobject]@{value=[object[]]@([pscustomobject]@{id='https://fixture.vault.azure.net/secrets/A'},[pscustomobject]@{id='https://fixture.vault.azure.net/secrets/a'},[pscustomobject]@{id='https://fixture.vault.azure.net/secrets/star*name';attributes=[pscustomobject]@{updated=2}})}}
  $script:Runtime.Rest.Reply=[Func[object,object]]{param($p)return $script:ListPage}
  foreach($filter in @('a','star`*name','*')){
   $s=InvokeCase $adapter List @{Filter=$filter;SortBy=if($family-eq'Blob'){'Size'}else{'DateTime'};SortDirection='Ascending'};Good $s;$v=$s.GetResult($true);$items=$v.Items
   $expected=if($filter-eq'a'){2}elseif($filter-eq'*'){3}else{1};Need ($v.Count-eq$expected-and$items.Count-eq$expected) 'Exact List type/cardinality'
   if($filter-eq'a'){Need ($items[0].FileName-ceq'A'-and$items[1].FileName-ceq'a') 'Case-insensitive primary ties use ordinal path final tie';if($family-eq'Blob'){Need ($null-eq$items[0].Size-and$null-eq$items[1].Size) 'Null sizes preserved'}else{Need ($null-eq$items[0].DateTime-and$null-eq$items[1].DateTime) 'Null updated dates preserved'}}
   $script:Observed['Additional.'+$family+'.List.'+$filter]=@{Count=[int]$v.Count;Names=@($items.FileName);NullMetric=if($family-eq'Blob'){@($items.Size)}else{@($items.DateTime)}}
  }
  Bad (InvokeCase $adapter List @{Filter='[a'});$script:Runtime.AssertContexts()
 }
}
