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
class Queue_AzureStorageQueue {
 [object]$MappedAdapter
 [object]$Native
 [SignalGraph.Signal]$Signal
 Queue_AzureStorageQueue(){$this.Initialize($null,$null)}
 Queue_AzureStorageQueue([object]$mappedAdapter){$this.MappedAdapter=$mappedAdapter;$this.Initialize($null,$null)}
 Queue_AzureStorageQueue([object]$mappedAdapter,[System.Delegate]$mapped){$this.MappedAdapter=$mappedAdapter;$this.Initialize($mapped,$null)}
 hidden [void] Initialize([System.Delegate]$mapped,[System.Delegate]$condenser){
  if($null-eq$mapped){$mapped=New-NativeTransportMapped}
  if($null-eq$condenser){$condenser=New-NativeTransportCondenser}
  $type='SovereignTrust.Adapters.Transport.StorageQueueAdapter' -as [type]
  $this.Native=[Activator]::CreateInstance($type,[object[]]@($mapped));$this.Signal=$this.Native.Signal
 }
 [SignalGraph.Signal] Construct([object]$configuration){return $this.Native.Construct($configuration)}
 [SignalGraph.Signal] Invoke([string]$slot,[string]$activity,[SignalGraph.Signal]$conduction,[object]$plan,[SignalGraph.Signal]$item){return $this.Native.Invoke($slot,$activity,$conduction,$plan,$item)}
 [object] ConvertKvpBlockToObject([string]$value){return $this.Native.ConvertKvpBlockToObject($value)}
 [object] ParsePathWithOptionalFilter([string]$value){return $this.Native.ParsePathWithOptionalFilter($value)}
}
function Resolve-Queue_AzureStorageQueue {return [Queue_AzureStorageQueue]::new()}
Export-ModuleMember -Function Resolve-Queue_AzureStorageQueue