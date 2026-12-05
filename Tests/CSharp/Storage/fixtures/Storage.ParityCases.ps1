param([string]$Lane)
$dir=Join-Path $script:RunRoot ("fixtures/"+$Lane)
[void][IO.Directory]::CreateDirectory($dir)
$script:Local=[pscustomobject]@{Module=$script:LocalModule}
function LocalCall([string]$command,[object[]]$arguments){return & $script:Local.Module {param($name,[object[]]$values) & $name @values} $command $arguments}
Case 'Local.JSON-XML-values' {
 [IO.File]::WriteAllText((Join-Path $dir 'values.json'),'{"False":false,"Zero":0,"Empty":"","Null":null,"Array":[1]}')
 [IO.File]::WriteAllText((Join-Path $dir 'values.xml'),'<root><value>PUBLIC</value></root>')
 $json=LocalCall Get-JsonFromFile @($dir,'values.json');Good $json;$v=$json.GetResult()
 Need ($v.False-is[bool]-and-not$v.False-and$v.Zero-eq0-and$v.Empty-ceq''-and$null-eq$v.Null-and@($v.Array).Count-eq1) 'Original/native JSON values'
 $xml=LocalCall Get-XmlFromFile @($dir,'values.xml');Good $xml;Need ($xml.GetResult().root.value-ceq'PUBLIC') 'XML value'
 $script:Observed['Local.Values']=@{False=$v.False;Zero=[int]$v.Zero;Empty=$v.Empty;Null=$v.Null;Array=@($v.Array);Xml=$xml.GetResult().root.value}
}
Case 'Local.missing-malformed-delete' {
 Bad (LocalCall Get-JsonFromFile @($dir,'missing.json'))
 [IO.File]::WriteAllText((Join-Path $dir 'bad.json'),'{');Bad (LocalCall Get-JsonFromFile @($dir,'bad.json'))
 Bad (LocalCall Get-XmlFromFile @($dir,'values.json'))
 $list=LocalCall Get-FileListFromDirectory @($dir);Good $list;Need (@($list.GetResult())-contains'values.json') 'Actual local membership'
 Good (LocalCall Remove-FileFromFileSystem @($dir,'bad.json'));Need (-not(Test-Path -LiteralPath (Join-Path $dir 'bad.json'))) 'Delete absence'
 $missing=LocalCall Remove-FileFromFileSystem @($dir,'absent.json');Good $missing;Need (-not$missing.HasResult()) 'Missing delete has no result'
}
Case 'Construct.route-jacket' {
 Good ($script:Blob.Construct([pscustomobject]@{Addresses=@('https://storage.invalid');Resource='test'}))
 Good ($script:Vault.Construct([pscustomobject]@{Addresses=@('https://fixture.vault.azure.net');Resource='fixture'}))
}
$source=Join-Path $dir 'source.bin';[IO.File]::WriteAllBytes($source,[byte[]]@(0,255,17))
$contentCases=@(@{Id='omitted';Add=$false;Value=$null},@{Id='null';Add=$true;Value=$null},@{Id='empty';Add=$true;Value=''},@{Id='false';Add=$true;Value=$false},@{Id='zero';Add=$true;Value=0},@{Id='text';Add=$true;Value='provided'},@{Id='bytes';Add=$true;Value=[byte[]]@(0,255,17)},@{Id='object';Add=$true;Value=[pscustomobject]@{value=7}})
foreach($row in $contentCases){
 Case ('Blob.Write.'+$row.Id) {
  $script:Runtime.Rest.Calls.Clear();$script:Runtime.Rest.Reply=[Func[object,object]]{param($plan)return 'ok'}
  $config=[ordered]@{VirtualPath='Folder/Blob';SourcePath=if($null-eq$row.Value){$source}else{$source+'.missing'}}
  if($row.Add){$config.Content=$row.Value}
  $before=$config|ConvertTo-Json -Depth 30 -Compress
  $signal=InvokeCase $script:Blob Write $config;Good $signal
  Need ($signal.GetResult()-ceq'https://storage.invalid/test/Folder/Blob'-and$script:Runtime.Rest.Calls.Count-eq1) 'Actual body dispatch URI/count'
  Need (($config|ConvertTo-Json -Depth 30 -Compress)-ceq$before) 'Input configuration mutated'
  $request=$script:Runtime.Rest.Calls[0].Item4.Config
  if($null-eq$row.Value){Need ($request.SourcePath-ceq[IO.Path]::GetFullPath($source)) 'Null/omitted selects SourcePath'}
  elseif($row.Id-eq'false'){Need ($request.Body-ceq'False') 'False content precedence'}
  elseif($row.Id-eq'zero'){Need ($request.Body-ceq'0') 'Zero content precedence'}
  elseif($row.Id-eq'bytes'){Need ($request.Body-is[byte[]]-and($request.Body-join',')-ceq'0,255,17') 'Binary request content'}
  $script:Observed['Blob.Write.'+$row.Id]=@{Uri=$request.Uri;Body=if($row.Id-eq'bytes'){@($request.Body)}elseif($row.Id-eq'object'){($request.Body|ConvertFrom-Json).value}else{$request.Body};ContentType=$request.ContentType;Source=if($null-eq$row.Value){'source.bin'}else{$request.SourcePath};Result=$signal.GetResult()}
  $script:Runtime.AssertContexts()
 }
}
Case 'Blob.Write.missing-data' {$script:Runtime.Rest.Calls.Clear();Bad (InvokeCase $script:Blob Write @{VirtualPath='blob'});Need ($script:Runtime.Rest.Calls.Count-eq0) 'Missing data dispatched'}
Case 'Blob.Exists-Delete-status-and-case' {
 $script:Runtime.Rest.Reply=[Func[object,object]]{param($p)return [pscustomobject]@{StatusCode=404;Headers=@{'x-ms-error-code'='BlobNotFound'}}}
 $exists=InvokeCase $script:Blob Exists @{VirtualPath='Folder/a b';PathSuffix='.json'};Good $exists;Need ($exists.GetResult()-is[bool]-and-not$exists.GetResult()) 'Exists404 false'
 $request=$script:Runtime.Rest.Calls[$script:Runtime.Rest.Calls.Count-1].Item4.Config;Need ($request.Uri-ceq'https://storage.invalid/test/Folder/a%20b.json') 'Case/encoding/suffix'
 $delete=InvokeCase $script:Blob Delete @{VirtualPath='blob'};Good $delete;Need (-not$delete.GetResult()) 'Delete404 false'
 $script:Observed['Blob.Status']=@{Exists=$exists.GetResult();Delete=$delete.GetResult();Uri=$request.Uri}
}
Case 'Blob.Read.detail-invalid-and-target' {
 $target=Join-Path $dir 'download.bin'
 $script:Runtime.Rest.Reply=[Func[object,object]]{param($p)[IO.File]::WriteAllBytes($p.Config.TargetPath,[byte[]]@(1,0,255));return $p.Config.TargetPath}
 $read=InvokeCase $script:Blob Read @{VirtualPath='blob';TargetPath=$target;ResultDetail=$true};Good $read
 Need ($read.GetResult().ByteLength-eq3-and$read.GetResult().Sha256.Length-eq64) 'Target detail receipt'
 $script:Observed['Blob.ReadDetail']=@{ByteLength=[long]$read.GetResult().ByteLength;Sha256=$read.GetResult().Sha256}
 $script:Runtime.Rest.Calls.Clear();Bad (InvokeCase $script:Blob Read @{VirtualPath='blob';ResultDetail='true'});Need ($script:Runtime.Rest.Calls.Count-eq0) 'Invalid detail dispatched'
}
Case 'Blob.Read.default-false-zero-empty' {
 $script:Runtime.Rest.Reply=[Func[object,object]]{param($p)return [SignalGraph.Signal]::Start('Missing').LogMessage('Critical','synthetic missing')}
 foreach($v in @($false,0,'')){$read=InvokeCase $script:Blob Read @{VirtualPath='blob';Content=$v};Good $read;Need ($read.GetResult()-ceq$v-and$read.GetResult().GetType()-eq$v.GetType()) 'Default typed value'}
}
Case 'Blob.List.pagination-filter-sort' {
 $script:Page=0
 $script:Runtime.Rest.Calls.Clear()
 $script:Runtime.Rest.Reply=[Func[object,object]]{param($p)$script:Page++;if($script:Page-eq1){return '<EnumerationResults><Blobs><Blob><Name>Case/a</Name><Properties><Content-Length>2</Content-Length></Properties></Blob></Blobs><NextMarker>m 1</NextMarker></EnumerationResults>'};return '<EnumerationResults><Blobs><Blob><Name>Case/b</Name><Properties><Content-Length>1</Content-Length></Properties></Blob></Blobs><NextMarker /></EnumerationResults>'}
 $list=InvokeCase $script:Blob List @{VirtualPath='Case';Filter='[ab]';SortBy='Size';SortDirection='Ascending'};Good $list
 Need ($list.GetResult().Count-eq2-and$list.GetResult().Items[0].FileName-ceq'b'-and$script:Runtime.Rest.Calls.Count-eq2) 'Blob source list sort/count'
 Need ($script:Runtime.Rest.Calls[1].Item4.Config.Uri.EndsWith('&marker=m%201')) 'Marker escaping'
 $script:Observed['Blob.List']=@{Count=[int]$list.GetResult().Count;Names=@($list.GetResult().Items.FileName);Sizes=@($list.GetResult().Items.Size)}
}
Case 'Vault.Read-Write-Exists-Delete' {
 $script:Runtime.Rest.Reply=[Func[object,object]]{param($p)return [pscustomobject]@{StatusCode=200;Response=[pscustomobject]@{value='PUBLIC';id='https://fixture.vault.azure.net/secrets/name/v1'}}}
 $read=InvokeCase $script:Vault Read @{VirtualPath='name'};Good $read;Need ($read.GetResult()-ceq'PUBLIC') 'Vault read'
 $write=InvokeCase $script:Vault Write @{VirtualPath='name';Content=[pscustomobject]@{a=1}};Good $write;Need ($write.GetResult()-ceq'https://fixture.vault.azure.net/secrets/name/v1') 'Vault write id'
 $delete=InvokeCase $script:Vault Delete @{VirtualPath='name'};Good $delete;Need ($delete.GetResult()-is[bool]-and$delete.GetResult()) 'Vault delete'
 $script:Runtime.Rest.Reply=[Func[object,object]]{param($p)return [pscustomobject]@{StatusCode=404}}
 $exists=InvokeCase $script:Vault Exists @{VirtualPath='name'};Good $exists;Need ($exists.GetResult()-is[bool]-and-not$exists.GetResult()) 'Vault exists404'
 $script:Observed['Vault.Values']=@{Read=$read.GetResult();Write=$write.GetResult();Delete=$delete.GetResult();Exists=$exists.GetResult()}
}
Case 'Vault.List.updated-prefix-pages' {
 $script:Page=0;$script:Runtime.Rest.Calls.Clear()
 $script:Runtime.Rest.Reply=[Func[object,object]]{param($p)$script:Page++;if($script:Page-eq1){return '{"value":[{"id":"https://fixture.vault.azure.net/secrets/pre-A","attributes":{"updated":10}}],"nextLink":"https://fixture.vault.azure.net/secrets?skip=2"}'};return '{"value":[{"id":"https://fixture.vault.azure.net/secrets/pre-B","attributes":{"updated":20}},{"id":"https://fixture.vault.azure.net/secrets/other"}]}'}
 $list=InvokeCase $script:Vault List @{VirtualPath='pre-';Filter='pre-?';SortBy='DateTime';SortDirection='Descending'};Good $list
 Need ($list.GetResult().Count-eq2-and$list.GetResult().Items[0].FileName-ceq'pre-B'-and$list.GetResult().Items[0].DateTime-ceq[DateTimeOffset]::FromUnixTimeSeconds(20).UtcDateTime.ToString('o')) 'Vault updated/sort/cardinality'
 Need ($script:Runtime.Rest.Calls.Count-eq2) 'Vault pagination'
 $script:Observed['Vault.List']=@{Count=[int]$list.GetResult().Count;Names=@($list.GetResult().Items.FileName);Dates=@($list.GetResult().Items.DateTime)}
}
Case 'Vault.List.directory-and-guarded-continuation' {
 $script:Runtime.Rest.Calls.Clear();$empty=InvokeCase $script:Vault List @{Type='Directory'};Good $empty;Need ($empty.GetResult().Count-eq0-and$script:Runtime.Rest.Calls.Count-eq0) 'Directory typed empty'
 $script:Runtime.Rest.Reply=[Func[object,object]]{param($p)return '{"value":[],"nextLink":"https://other.vault.azure.net/secrets?skip=1"}'}
 Bad (InvokeCase $script:Vault List @{});Need ($script:Runtime.Rest.Calls.Count-eq1) 'Guard before next page'
}
Case 'Vault.failed-page-unsupported-and-write-type' {
 $script:Runtime.Rest.Reply=[Func[object,object]]{param($p)return [SignalGraph.Signal]::Start('Cancelled').LogMessage('Critical','synthetic cancellation')}
 Bad (InvokeCase $script:Vault List @{});Bad (InvokeCase $script:Vault NotAnActivity @{VirtualPath='name'})
 Bad (InvokeCase $script:Vault Write @{VirtualPath='name';Content=$false});Bad (InvokeCase $script:Vault Read @{VirtualPath='name';SourcePath=$source})
}
Case 'Context-and-owned-ledger' {
 $script:Runtime.AssertContexts()
 $files=@(Get-ChildItem -LiteralPath $dir -File -Recurse)
 Need ($files.Count-le32-and($files|Measure-Object Length -Sum).Sum-le4194304) 'Owned result size'
 Need (@($files|Where-Object{-not$_.FullName.StartsWith([IO.Path]::GetFullPath($dir),[StringComparison]::OrdinalIgnoreCase)}).Count-eq0) 'Outside output'
}
