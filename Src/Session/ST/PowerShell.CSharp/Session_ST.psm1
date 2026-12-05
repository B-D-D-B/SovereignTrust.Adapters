class Session_ST {
 [SovereignTrust.Foundation.Classes.Adapters.MappedSessionAdapter]$MappedAdapter
 [object]$Native
 [SignalGraph.Signal]$Signal
 Session_ST(){$this.Native=[SovereignTrust.Adapters.Lifecycle.SessionSTAdapter]::new()}
 Session_ST([SovereignTrust.Foundation.Classes.Adapters.MappedSessionAdapter]$mapped){$this.MappedAdapter=$mapped;$this.Native=[SovereignTrust.Adapters.Lifecycle.SessionSTAdapter]::new($mapped)}
 [SignalGraph.Signal] Construct([object]$dictionary){$s=$this.Native.Construct($dictionary);$this.Signal=$this.Native.Signal;return $s}
 [SignalGraph.Signal] Invoke([string]$slot,[string]$activity,[SignalGraph.Signal]$conduction,[object]$plan,[SignalGraph.Signal]$item){$this.Native.Signal=$this.Signal;return $this.Native.Invoke($slot,$activity,$conduction,$plan,$item)}
}
function Resolve-Session_ST {return [Session_ST]::new()}
Export-ModuleMember -Function Resolve-Session_ST
