using System;
using System.Linq;
using V = SignalGraph.ValueData;
using SignalGraph;
using SovereignTrust.Foundation.Classes.Adapters;
using SovereignTrust.Foundation.Wrappers.Adapters;
using static SovereignTrust.Adapters.Lifecycle.LifecycleValues;
namespace SovereignTrust.Adapters.Lifecycle;

public sealed class SessionSTAdapter : IAdapterInvoker
{
    public MappedSessionAdapter MappedAdapter
    {
        get;
    }
    public Signal Signal
    {
        get; set;
    }
    public SessionSTAdapter()
    {
    }
    public SessionSTAdapter(MappedSessionAdapter mappedAdapter)
    {
        MappedAdapter = mappedAdapter;
    }
    public Signal Construct(object dictionary)
    {
        var operation = SignalGraph.Signal.Start("Session_ST");
        try
        {
            if (dictionary == null)
            {
                return operation.LogMessage(SignalLevel.Critical, "Cannot construct Session_ST — provided dictionary is null.");
            }
            Signal = SignalGraph.Signal.Start("Session_ST");
            var jacket = SignalGraph.Signal.Start("Session_ST");
            Signal.SetJacket(jacket);
            jacket.SetResult(dictionary);
            operation.LogMessage(SignalLevel.Information, "Session_ST constructed successfully with provided jacket.");
        }
        catch (Exception error) { operation.LogMessage(SignalLevel.Critical, "Error constructing Session_ST: " + error.Message, null, error); }
        return operation;
    }
    public Signal Invoke(string slot, string activity, Signal conduction, object plan, Signal item)
    {
        var invocation = SignalGraph.Signal.Start("Token_Environment.Invoke");
        try
        {
            var operation = SignalGraph.Signal.Start("Session_ST:" + S(plan, "Name"));
            var path = Get(plan, "Path") as string;
            if (string.IsNullOrEmpty(path))
            {
                throw new ArgumentException("Path is required.");
            }
            var existing = SignalPath.Resolve(source: Signal, path: path, missingSeverity: SignalLevel.Information);
            operation.MergeSignal(existing);
            if (existing.Failure()) { invocation.MergeSignal(operation); return invocation; }
            var found = existing.Result;
            if (existing.PathOutcome.ResolutionStatus == PathResolutionStatus.Found)
            {
                operation.SetResult(found);
            }
            else
            {
                var jacket = item.GetJacket();
                var added = Mutations.AddPathToDictionary(Signal, path, jacket);
                operation.MergeSignal(added);
                if (added.Failure()) { invocation.MergeSignal(operation); return invocation; }
                operation.SetResult(jacket);
            }
            invocation.MergeSignal(operation);
            if (operation.Success())
            {
                invocation.SetResult(operation.GetResult());
                invocation.LogMessage(SignalLevel.Information, "✅ Ran successfully.");
            }
        }
        catch (Exception error) { invocation.LogMessage(SignalLevel.Critical, "🔥 Exception in Token_Environment.Invoke: " + error.Message, null, error); }
        return invocation;
    }
}
