function New-NativeDataBearerResolver {
 $body={param($plan,$audience)
  $signal=SovereignTrust.Foundation\Resolve-BearerToken -Plan $plan -Address $audience | Select-Object -Last 1
  return ,$signal
 }
 return ($body -as ('SovereignTrust.Adapters.Data.DataBearerResolver' -as [type]))
}
function New-NativeDataMappedInvocation {
 $body={param($adapter,$activity,$conduction,$plan,$item)
  $signal=SovereignTrust.Foundation\Invoke-MappedAdapter -Adapter $adapter -Activity $activity -Signal $conduction -Plan $plan -ItemSignal $item
  return ,$signal
 }
 return ($body -as ('SovereignTrust.Adapters.Data.MappedDataInvocation' -as [type]))
}
class Data_AzureDataExplorer {
 [object]$MappedAdapter
 [object]$Native
 [SignalGraph.Signal]$Signal
 Data_AzureDataExplorer(){$this.Initialize($null,$null,$null)}
 Data_AzureDataExplorer([object]$mappedAdapter){$this.MappedAdapter=$mappedAdapter;$this.Initialize($null,$null,$null)}
 Data_AzureDataExplorer([object]$mappedAdapter,[System.Delegate]$bearer,[System.Delegate]$handlerFactory,[System.Delegate]$mapped){$this.MappedAdapter=$mappedAdapter;$this.Initialize($bearer,$handlerFactory,$mapped)}
 hidden [void] Initialize([System.Delegate]$bearer,[System.Delegate]$handlerFactory,[System.Delegate]$mapped){
  if($null-eq$bearer){$bearer=New-NativeDataBearerResolver}
  if($null-eq$mapped){$mapped=New-NativeDataMappedInvocation}
  $type='SovereignTrust.Adapters.Data.AzureDataExplorerAdapter' -as [type]
  $this.Native=[Activator]::CreateInstance($type,[object[]]@($bearer,$handlerFactory,$mapped));$this.Signal=$this.Native.Signal
 }
 [SignalGraph.Signal] Construct([object]$configuration){return $this.Native.Construct($configuration)}
 [SignalGraph.Signal] Invoke([string]$slot,[string]$activity,[SignalGraph.Signal]$conduction,[object]$plan,[SignalGraph.Signal]$item){return $this.Native.Invoke($slot,$activity,$conduction,$plan,$item)}
}
function Resolve-Data_AzureDataExplorer {return [Data_AzureDataExplorer]::new()}
Export-ModuleMember -Function Resolve-Data_AzureDataExplorer