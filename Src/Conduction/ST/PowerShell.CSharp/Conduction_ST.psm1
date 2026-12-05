function New-ConductionSTNative([object]$mapped) {
 $invokeMapped={param($adapter,$activity,$conduction,$plan,$item) $r=SovereignTrust.Foundation\Invoke-MappedAdapter -Adapter $adapter -Activity $activity -Signal $conduction -Plan $plan -ItemSignal $item|Select-Object -Last 1;return ,$r}-as('SovereignTrust.Adapters.Transport.MappedTransportInvocation'-as[type])
 $invokeCondenser={param($slot,$activity,$conduction,$plan,$item) $r=SovereignTrust.Foundation\Invoke-CondenserAdapter -Slot $slot -Activity $activity -Signal $conduction -Plan $plan -ItemSignal $item|Select-Object -Last 1;return ,$r}-as('SovereignTrust.Adapters.Transport.CondenserTransportInvocation'-as[type])
 return [SovereignTrust.Adapters.Lifecycle.ConductionSTAdapter]::new($mapped,$invokeMapped,$invokeCondenser)
}
class Conduction_ST {
 [object]$MappedAdapter
 [object]$Native
 [SignalGraph.Signal]$Signal
 Conduction_ST(){$this.Native=New-ConductionSTNative $null}
 Conduction_ST([object]$mapped){$this.MappedAdapter=$mapped;$this.Native=New-ConductionSTNative $mapped}
 [SignalGraph.Signal] Construct([object]$dictionary){$s=$this.Native.Construct($dictionary);$this.Signal=$this.Native.Signal;return $s}
 [SignalGraph.Signal] Invoke([string]$slot,[string]$activity,[SignalGraph.Signal]$conduction,[object]$plan,[SignalGraph.Signal]$item){$this.Native.Signal=$this.Signal;return $this.Native.Invoke($slot,$activity,$conduction,$plan,$item)}
}
function Resolve-Conduction_ST {return [Conduction_ST]::new()}
Export-ModuleMember -Function Resolve-Conduction_ST
