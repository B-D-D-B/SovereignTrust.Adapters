using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using SignalGraph;
using SovereignTrust.Foundation.Wrappers.Adapters;
using V = SignalGraph.ValueData;
using static SovereignTrust.Adapters.Data.DataValues;

namespace SovereignTrust.Adapters.Data;
public sealed class AzureDataExplorerAdapter : IAdapterInvoker
{
    readonly DataBearerResolver bearer;
    readonly Func<HttpMessageHandler> handlers;
    readonly MappedDataInvocation mapped;
    object configuration;
    public Signal Signal {get;}=SignalGraph.Signal.Start("Data_AzureDataExplorer");
    public AzureDataExplorerAdapter():this(null,null,null){}
    public AzureDataExplorerAdapter(DataBearerResolver bearerResolver,Func<HttpMessageHandler> handlerFactory,MappedDataInvocation mappedInvocation)
    {bearer=bearerResolver;handlers=handlerFactory??(()=>new HttpClientHandler{AllowAutoRedirect=false});mapped=mappedInvocation;}
    public Signal Construct(object config)
    {
        var op=SignalGraph.Signal.Start("Data_AzureDataExplorer.Construct");
        try{configuration=DataResourceRoutes.Normalize(config,"AzureDataExplorer");var jacket=SignalGraph.Signal.Start("Data_AzureDataExplorer.Jacket");jacket.SetResult(configuration);Signal.SetJacket(jacket);op.SetResult(this);}catch{Fail(op,"Could not construct AzureDataExplorer adapter.");}return op;
    }
    public Signal Invoke(string slot,string activity,Signal conduction,object plan,Signal item)
    {
        var op=SignalGraph.Signal.Start("Data_AzureDataExplorer.Invoke:"+slot+"."+activity,item);
        try{
            if(conduction==null)return Fail(op,"Null ConductionSignal passed to Data_AzureDataExplorer.Invoke().");op.SetJacket(conduction);
            if(string.IsNullOrEmpty(activity))return op.LogMessage("Warning","No Activity provided to Data_AzureDataExplorer.Invoke().");
            string modern=new[]{"Admin","Query","Write","Delete"}.FirstOrDefault(s=>s.Equals(activity,StringComparison.OrdinalIgnoreCase));
            if(modern!=null){var result=Modern(plan,modern);if(op.MergeSignalAndVerifyFailure(result))return op;if(!result.HasResult())return Fail(op,modern+" completed without a result.");op.SetResult(result.GetResult());return op;}
            var config=Get(plan,"Config");if(config==null)op.LogMessage("Warning","StorageQueue Config not found on Plan.Config (no fallback enabled).");
            if(activity.Equals("WriteItem",StringComparison.OrdinalIgnoreCase)) {
                if(config==null)return Fail(op,"InvalidConfig");foreach(string f in new[]{"TableName","MappingName","ContentKey"})if(Has(config,f))return Fail(op,"Legacy Config."+f+" is not supported; use Config.ADX."+f+".");
                var adx=Get(config,"ADX");if(!Has(adx,"TableName")||!Has(adx,"MappingName"))return Fail(op,"Legacy ADX path resolution failed.");
                var rows=Paths.Required(item,"*.#."+S(adx,"ContentKey","Content")+".@");if(rows is string json)rows=V.Parse(json);
                string body=string.Join("\n",A(rows).Select(row=>V.Json(row)));
                var clone=V.Clone(plan);var cfg=Get(clone,"Config");string host=string.Join(" ",A(Get(configuration,"Addresses")).Select(Text));
                Paths.WriteMember(cfg,"Uri",host+"/v1/rest/ingest/"+S(configuration,"Resource")+"/"+S(adx,"TableName"));Paths.WriteMember(cfg,"Method","Post");Paths.WriteMember(cfg,"Host",host);Paths.WriteMember(cfg,"CacheAccessToken",true);Paths.WriteMember(cfg,"Body",body);Paths.WriteMember(cfg,"Querystring","?streamFormat=json&mappingName="+S(adx,"MappingName"));
                if(mapped==null)throw new InvalidOperationException("Mapped REST invocation unavailable.");op.MergeSignal(mapped("Condenser.Rest","Get",conduction,clone,item));return op;
            }
            if(activity.Equals("WriteBatch",StringComparison.OrdinalIgnoreCase)) {
                string id=Text(Paths.Read(item,"%.@.MessageId")),receipt=Text(Paths.Read(item,"%.@.PopReceipt"));var clone=V.Clone(plan);string host=string.Join(" ",A(Get(configuration,"Addresses",1)).Select(Text));
                Paths.WriteMember(clone,"QueryString","/"+id+"?popreceipt="+Uri.EscapeDataString(receipt));Paths.WriteMember(clone,"Uri",host+"/"+S(configuration,"Resource","1"));Paths.WriteMember(clone,"Host",host);Paths.WriteMember(clone,"CacheAccessToken",true);
                if(mapped==null)throw new InvalidOperationException("Mapped REST invocation unavailable.");if(op.MergeSignalAndVerifyFailure(mapped("Condenser.Rest","Delete",conduction,clone,item)))return op;
                var unresolved=SignalGraph.Signal.Start("StorageQueue.AckItem.Unresolved",item);op.MergeSignal(unresolved);if(unresolved.Success()){op.SetResult(unresolved.GetResult(true));op.LogMessage("Information","✅ "+slot+"."+activity+" succeeded.");}else op.LogMessage("Warning",slot+"."+activity+" did not succeed.");return op;
            }
            return Fail(op,"Unsupported Data AzureDataExplorer activity: "+activity);
        }catch(Exception error){Fail(op,"🔥 Exception in Data_AzureDataExplorer.Invoke: "+error.Message);}return op;
    }
    Signal Modern(object plan,string activity)
    {
        var op=SignalGraph.Signal.Start("Data_AzureDataExplorer."+activity);(string Uri,string Database,string Command) input;
        try{input=AdxContracts.Input(configuration,plan,activity);}catch(Exception e){return Fail(op,activity=="Admin"?"ADX Admin "+e.Message+".":"ADX "+activity+" InvalidInput.");}
        string requestId="ADX"+activity+";"+Guid.NewGuid().ToString("N"),token;
        try{var signal=bearer?.Invoke(plan,"https://api.kusto.windows.net");if(signal==null||!signal.Success()||!signal.HasResult()||signal.GetResult() is not string t||string.IsNullOrWhiteSpace(t))throw new InvalidOperationException();token=t;}
        catch{return Fail(op,"ADX "+activity+" TokenUnavailable; correlation "+requestId+".");}
        string content;int status;
        try{using var handler=handlers()??throw new InvalidOperationException();using var client=new HttpClient(handler,false){Timeout=TimeSpan.FromSeconds(30)};using var request=AdxContracts.Request(input.Uri,input.Database,input.Command,token,requestId);using var response=client.SendAsync(request).GetAwaiter().GetResult();status=(int)response.StatusCode;content=response.Content.ReadAsStringAsync().GetAwaiter().GetResult();}
        catch{return Fail(op,"ADX "+activity+" OutcomeUnknown; correlation "+requestId+".");}
        if(status<200||status>=300) {
            if(activity=="Admin") {var parsed=V.Parse(content);var error=Get(parsed,"error");return Fail(op,"ADX Admin HttpFailure; correlation "+requestId+". (Message: "+S(error,"message")+", Code: "+S(error,"code")+", ActivityId: "+S(error,"activityId")+" , StatusCode: "+status+")");}
            return Fail(op,"ADX "+activity+" HttpFailure; correlation "+requestId+".");
        }
        try{op.SetResult(AdxContracts.Response(content,activity));}catch{return Fail(op,"ADX "+activity+" ResponseFailure; correlation "+requestId+".");}return op;
    }
}
