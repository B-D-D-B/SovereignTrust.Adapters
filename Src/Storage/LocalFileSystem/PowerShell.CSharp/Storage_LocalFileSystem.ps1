class Storage_LocalFileSystem {
 [object]$Native
 [object]$Jacket
 Storage_LocalFileSystem(){ $this.Native=New-Object 'SovereignTrust.Adapters.Storage.LocalFileSystemAdapter' }
 [SignalGraph.Signal] Construct([object]$configuration){$result=$this.Native.Construct($configuration);$this.Jacket=$this.Native.Jacket;return $result}
 [SignalGraph.Signal] ReadObjectAsJson([string]$folder,[string]$fileName){return $this.Native.ReadObjectAsJson($folder,$fileName)}
 [SignalGraph.Signal] ReadObjectAsXml([string]$folder,[string]$fileName){return $this.Native.ReadObjectAsXml($folder,$fileName)}
 [SignalGraph.Signal] DeleteFile([string]$folder,[string]$fileName){return $this.Native.DeleteFile($folder,$fileName)}
 [SignalGraph.Signal] ListDirectoryObjects([string]$folder){return $this.Native.ListDirectoryObjects($folder)}
}