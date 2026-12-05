function New-IntelligenceNative {
 $mapped={param($adapter,$activity,$conduction,$plan,$item) $r=SovereignTrust.Foundation\Invoke-MappedAdapter -Adapter $adapter -Activity $activity -Signal $conduction -Plan $plan -ItemSignal $item|Select-Object -Last 1;return ,$r}-as('SovereignTrust.Adapters.Transport.MappedTransportInvocation'-as[type])
 $condenser={param($slot,$activity,$conduction,$plan,$item) $r=SovereignTrust.Foundation\Invoke-CondenserAdapter -Slot $slot -Activity $activity -Signal $conduction -Plan $plan -ItemSignal $item|Select-Object -Last 1;return ,$r}-as('SovereignTrust.Adapters.Transport.CondenserTransportInvocation'-as[type])
 return [SovereignTrust.Adapters.Intelligence.CodexCLIAdapter]::new($condenser)
}
class Intelligence_CodexCLI {
 [object]$MappedAdapter
 [object]$Native
 [SignalGraph.Signal]$Signal
 [object]$Configuration
 Intelligence_CodexCLI(){$this.Native=New-IntelligenceNative}
 Intelligence_CodexCLI([object]$mapped){$this.MappedAdapter=$mapped;$this.Native=New-IntelligenceNative}
 Intelligence_CodexCLI([object]$mapped,[SovereignTrust.Adapters.Intelligence.CodexCLIAdapter]$native){$this.MappedAdapter=$mapped;$this.Native=$native}
 [SignalGraph.Signal] Construct([object]$dictionary){$s=$this.Native.Construct($dictionary);$this.Signal=$this.Native.Signal;$this.Configuration=$this.Native.Configuration;if(!$s.Failure()-and$s.HasResult()-and[object]::ReferenceEquals($s.GetResult(),$this.Native)){$s.SetResult($this)|Out-Null};return $s}
 [SignalGraph.Signal] Invoke([string]$slot,[string]$activity,[SignalGraph.Signal]$conduction,[object]$plan,[SignalGraph.Signal]$item){$this.Native.Signal=$this.Signal;$this.Native.Configuration=$this.Configuration;return $this.Native.Invoke($slot,$activity,$conduction,$plan,$item)}
}
function Resolve-Intelligence_CodexCLI {return [Intelligence_CodexCLI]::new()}
Export-ModuleMember -Function Resolve-Intelligence_CodexCLI