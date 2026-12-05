function New-NativeTransportMapped {
 $callback={param($adapter,$activity,$conduction,$plan,$item)
  $result=SovereignTrust.Foundation\Invoke-MappedAdapter -Adapter $adapter -Activity $activity -Signal $conduction -Plan $plan -ItemSignal $item | Select-Object -Last 1
  return ,$result
 }
 return ($callback -as ('SovereignTrust.Adapters.Transport.MappedTransportInvocation' -as [type]))
}
function New-NativeTransportCondenser {
 $callback={param($slot,$activity,$conduction,$plan,$item)
  $result=SovereignTrust.Foundation\Invoke-CondenserAdapter -Slot $slot -Activity $activity -Signal $conduction -Plan $plan -ItemSignal $item | Select-Object -Last 1
  return ,$result
 }
 return ($callback -as ('SovereignTrust.Adapters.Transport.CondenserTransportInvocation' -as [type]))
}
class Satellite_AzureApplicationInsights {
 [object]$MappedAdapter
 [object]$Native
 [SignalGraph.Signal]$Signal
 Satellite_AzureApplicationInsights(){$this.Initialize($null,$null)}
 Satellite_AzureApplicationInsights([object]$mappedAdapter){$this.MappedAdapter=$mappedAdapter;$this.Initialize($null,$null)}
 Satellite_AzureApplicationInsights([object]$mappedAdapter,[System.Delegate]$mapped,[System.Delegate]$condenser){$this.MappedAdapter=$mappedAdapter;$this.Initialize($mapped,$condenser)}
 hidden [void] Initialize([System.Delegate]$mapped,[System.Delegate]$condenser){
  if($null-eq$mapped){$mapped=New-NativeTransportMapped}
  if($null-eq$condenser){$condenser=New-NativeTransportCondenser}
  $type='SovereignTrust.Adapters.Transport.ApplicationInsightsAdapter' -as [type]
  $this.Native=[Activator]::CreateInstance($type,[object[]]@($mapped,$condenser));$this.Signal=$this.Native.Signal
 }
 [SignalGraph.Signal] Construct([object]$configuration){return $this.Native.Construct($configuration)}
 [SignalGraph.Signal] Invoke([string]$slot,[string]$activity,[SignalGraph.Signal]$conduction,[object]$plan,[SignalGraph.Signal]$item){return $this.Native.Invoke($slot,$activity,$conduction,$plan,$item)}

}
function Resolve-Satellite_AzureApplicationInsights {return [Satellite_AzureApplicationInsights]::new()}
Export-ModuleMember -Function Resolve-Satellite_AzureApplicationInsights