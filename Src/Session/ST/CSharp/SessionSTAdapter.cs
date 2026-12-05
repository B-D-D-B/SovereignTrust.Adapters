using System;
using System.Linq;
using V = SovereignTrust.Foundation.Utilities.Values.NativeValues;
using SignalGraph;
using SovereignTrust.Foundation.Classes.Adapters;
using SovereignTrust.Foundation.Wrappers.Adapters;
using static SovereignTrust.Adapters.Lifecycle.LifecycleValues;
namespace SovereignTrust.Adapters.Lifecycle;
public sealed class SessionSTAdapter : IAdapterInvoker
{
    public MappedSessionAdapter MappedAdapter {get;}
    public Signal Signal {get;set;}
    public SessionSTAdapter(){}
    public SessionSTAdapter(MappedSessionAdapter mappedAdapter){MappedAdapter=mappedAdapter;}
    public Signal Construct(object dictionary)
    {
        var op=SignalGraph.Signal.Start("Session_ST");try{if(dictionary==null)return op.LogMessage("Critical","Cannot construct Session_ST — provided dictionary is null.");Signal=SignalGraph.Signal.Start("Session_ST");var jacket=SignalGraph.Signal.Start("Session_ST");Signal.SetJacket(jacket);jacket.SetResult(dictionary);op.LogMessage("Information","Session_ST constructed successfully with provided jacket.");}catch(Exception error){op.LogMessage("Critical","Error constructing Session_ST: "+error.Message,null,error);}return op;
    }
    public Signal Invoke(string slot,string activity,Signal conduction,object plan,Signal item)
    {
        var outer=SignalGraph.Signal.Start("Token_Environment.Invoke");try{
            var op=SignalGraph.Signal.Start("Session_ST:"+S(plan,"Name"));var path=Get(plan,"Path") as string;
            if(string.IsNullOrEmpty(path))throw new ArgumentException("Path is required.");
            var existing=Read(Signal,path,"Information");if(!existing.HasResult()&&V.TryRead(Signal,path,out var found)&&found!=null){existing=SignalGraph.Signal.Start("Resolve-PathFromDictionary",Signal);existing.SetResult(found);}op.MergeSignal(existing);
            if(existing.HasResult())op.SetResult(existing.GetResult());else{var jacket=item.GetJacket();var segments=Paths.Split(path,'.');object metadataParent=null;bool metadata=segments.Count>1&&V.TryRead(Signal,string.Join(".",segments.Take(segments.Count-1)),out metadataParent)&&V.IsMetadataObject(metadataParent);
                if(metadata){var leaf=segments[segments.Count-1].Trim('\'','"');var added=SignalGraph.Signal.Start("Add-PathToDictionary",metadataParent);try{V.SetMember(metadataParent,leaf,jacket);added.SetResult(metadataParent);}catch(Exception error){added.LogMessage("Critical",error.Message,null,error);}op.MergeSignal(added);}else op.MergeSignal(Mutations.AddPathToDictionary(Signal,path,jacket));op.SetResult(jacket);}
            outer.MergeSignal(op);if(op.Success()){outer.SetResult(op.GetResult());outer.LogMessage("Information","✅ Ran successfully.");}else outer.LogMessage("Warning","Failed to Run.");
        }catch(Exception error){outer.LogMessage("Critical","🔥 Exception in Token_Environment.Invoke: "+error.Message,null,error);}return outer;
    }
}
