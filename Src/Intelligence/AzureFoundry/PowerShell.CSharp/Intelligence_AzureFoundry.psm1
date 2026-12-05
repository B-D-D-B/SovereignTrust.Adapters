function New-IntelligenceNative {
 $mapped={param($adapter,$activity,$conduction,$plan,$item) $r=SovereignTrust.Foundation\Invoke-MappedAdapter -Adapter $adapter -Activity $activity -Signal $conduction -Plan $plan -ItemSignal $item|Select-Object -Last 1;return ,$r}-as('SovereignTrust.Adapters.Transport.MappedTransportInvocation'-as[type])
 $condenser={param($slot,$activity,$conduction,$plan,$item) $r=SovereignTrust.Foundation\Invoke-CondenserAdapter -Slot $slot -Activity $activity -Signal $conduction -Plan $plan -ItemSignal $item|Select-Object -Last 1;return ,$r}-as('SovereignTrust.Adapters.Transport.CondenserTransportInvocation'-as[type])
 return [SovereignTrust.Adapters.Intelligence.AzureFoundryAdapter]::new($mapped,$condenser)
}
class Intelligence_AzureFoundry {
 [object]$MappedAdapter
 [object]$Native
 [SignalGraph.Signal]$Signal
 [object]$Settings
 Intelligence_AzureFoundry(){$this.Native=New-IntelligenceNative}
 Intelligence_AzureFoundry([object]$mapped){$this.MappedAdapter=$mapped;$this.Native=New-IntelligenceNative}
 Intelligence_AzureFoundry([object]$mapped,[SovereignTrust.Adapters.Intelligence.AzureFoundryAdapter]$native){$this.MappedAdapter=$mapped;$this.Native=$native}
 [SignalGraph.Signal] Construct([object]$dictionary){$s=$this.Native.Construct($dictionary);$this.Signal=$this.Native.Signal;$this.Settings=$this.Native.Settings;return $s}
 [SignalGraph.Signal] Invoke([string]$slot,[string]$activity,[SignalGraph.Signal]$conduction,[object]$plan,[SignalGraph.Signal]$item){$this.Native.Signal=$this.Signal;$this.Native.Settings=$this.Settings;return $this.Native.Invoke($slot,$activity,$conduction,$plan,$item)}
}
function Resolve-Intelligence_AzureFoundry {return [Intelligence_AzureFoundry]::new()}
Export-ModuleMember -Function Resolve-Intelligence_AzureFoundry