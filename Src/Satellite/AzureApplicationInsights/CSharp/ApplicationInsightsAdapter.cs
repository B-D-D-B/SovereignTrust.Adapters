using System;
using System.Collections;
using System.Linq;
using System.Text.Json;
using SignalGraph;
using SovereignTrust.Foundation.Wrappers.Adapters;
using V = SovereignTrust.Foundation.Utilities.Values.NativeValues;
using static SovereignTrust.Adapters.Transport.TransportValues;

namespace SovereignTrust.Adapters.Transport;
public sealed class ApplicationInsightsAdapter : IAdapterInvoker
{
    readonly MappedTransportInvocation mapped;
    readonly CondenserTransportInvocation condenser;
    object jacket;
    public Signal Signal { get; } = SignalGraph.Signal.Start("Satellite_AzureApplicationInsights");
    public ApplicationInsightsAdapter(MappedTransportInvocation mapped, CondenserTransportInvocation condenser) { this.mapped = mapped; this.condenser = condenser; }
    public Signal Construct(object configuration)
    {
        var op = SignalGraph.Signal.Start("Satellite_AzureApplicationInsights.Construct");
        try { jacket = TransportResourceRoutes.Normalize(configuration, "AzureApplicationInsights"); Attach(Signal, jacket); op.LogMessage("Information", "Satellite_AzureApplicationInsights constructed successfully with provided jacket."); }
        catch (Exception error) { Fail(op, "Telemetry jacket is invalid. " + error.Message); } return op;
    }
    static bool Whole(object value) => V.Unwrap(value) is byte or sbyte or short or ushort or int or uint or long or ulong;
    public Signal Invoke(string slot, string activity, Signal conduction, object plan, Signal item)
    {
        var op = SignalGraph.Signal.Start("Satellite_AzureApplicationInsights.Invoke:" + slot + "." + activity, conduction);
        try
        {
            if (conduction == null) return Fail(op, "Null ConductionSignal passed to Satellite_AzureApplicationInsights.Invoke()");
            if (string.IsNullOrEmpty(activity)) return Warn(op, "No Activity provided to Satellite_AzureApplicationInsights.Invoke()");
            var config = Get(plan, "Config"); if (!V.Truth(config)) Warn(op, "StorageNetwork Config not found on Plan.Config (no fallback enabled).");
            switch (activity.ToLowerInvariant())
            {
                case "emitsignalfull": foreach (var entry in item.Entries) entry.AddTag("Skip"); break;
                case "emitentries":
                case "emitsignal":
                    var key = "TelemetryHandled_" + activity; var graph = item.GetPointer() as Graph; if (graph == null) return Fail(op, "Telemetry emission requires an item graph.");
                    if (graph.Grid.Contains(key) && Merge(op, graph.UnRegisterSignal(key))) return op;
                    var token = Read(Signal, "%.@.PlanTokens." + activity); var tokenSignal = SignalGraph.Signal.Start("Resolve-PathFromDictionary"); tokenSignal.SetResult(token);
                    if (condenser == null) throw new InvalidOperationException("Condenser invocation is unavailable.");
                    var cached = condenser("Token", "Parse", conduction, D("Key", token), tokenSignal); if (Merge(op, cached)) return op;
                    var completed = condenser("Conduction", "ST", conduction, Clone(cached.GetResult()), item); var failed = Merge(op, completed); var handled = Read(item, "*.#." + key + ".@");
                    if (handled != null && Get(handled, "Result") is bool) op.SetResult(handled);
                    if (!op.HasResult() && !failed) Fail(op, "Missing handled telemetry result at " + key + "."); if (failed) return op; break;
                case "sendmessage":
                    var bodySignal = Send(mapped, "Token.Memory", "Get", conduction, D("Path", Get(plan, "Path")), item); if (Merge(op, bodySignal) || !bodySignal.HasResult()) { if (!op.Failure()) Fail(op, "Telemetry body is missing."); return op; }
                    if (bodySignal.GetResult() is not string body || string.IsNullOrWhiteSpace(body)) return Fail(op, "Telemetry body must be nonempty JSON text.");
                    int count; try { using var document = JsonDocument.Parse(body); var root = document.RootElement; if (root.ValueKind == JsonValueKind.Object) count = 1; else if (root.ValueKind == JsonValueKind.Array && root.GetArrayLength() > 0 && root.EnumerateArray().All(v => v.ValueKind == JsonValueKind.Object)) count = root.GetArrayLength(); else return Fail(op, "Telemetry body must contain an object or a nonempty array of objects."); } catch (JsonException) { return Fail(op, "Telemetry body is not valid JSON."); }
                    var countKey = S(config, "CountKey"); if (string.IsNullOrWhiteSpace(countKey) || item.GetPointer() == null) return Fail(op, "Telemetry CountKey and item graph are required.");
                    if (Merge(op, ((Graph)item.GetPointer()).RegisterResultAsSignal(countKey, count))) return op;
                    var sent = Send(mapped, "Condenser.Rest", "Post", conduction, Plan(D("Body", body, "Method", "Post", "SkipBearerToken", true, "Uri", Get(jacket, "Addresses"))), item); if (Merge(op, sent)) return op; op.SetResult(sent.GetResult()); break;
                case "handleresponse":
                    var raw = Get(config, "RawResponse"); var sentValue = Get(config, "ItemsSent"); var handledKey = S(config, "HandledResultKey"); if (raw == null || sentValue == null || string.IsNullOrWhiteSpace(handledKey) || item.GetPointer() == null) return Fail(op, "HandleResponse requires a receipt, sent count, handled key and item graph.");
                    if (raw is string text) { try { raw = V.Parse(text); } catch { return Fail(op, "HandleResponse receipt is not valid JSON."); } }
                    if (raw is not IDictionary && !V.IsMetadataObject(raw)) return Fail(op, "HandleResponse receipt must be an object.");
                    if (!Has(raw, "itemsReceived") || !Has(raw, "itemsAccepted")) return Fail(op, "HandleResponse receipt lacks required counts.");
                    var receivedValue = Get(raw, "itemsReceived"); var acceptedValue = Get(raw, "itemsAccepted"); if (!Whole(sentValue) || !Whole(receivedValue) || !Whole(acceptedValue)) return Fail(op, "HandleResponse counts must be whole nonnegative integers.");
                    long sentCount, received, accepted; try { sentCount = Convert.ToInt64(sentValue); received = Convert.ToInt64(receivedValue); accepted = Convert.ToInt64(acceptedValue); } catch (OverflowException) { return Fail(op, "HandleResponse count exceeds supported range."); }
                    var errors = Get(raw, "errors"); if (sentCount <= 0 || received < 0 || accepted < 0 || accepted > received || received > sentCount || errors != null && errors is not Array) return Fail(op, "HandleResponse receipt counts or errors are invalid.");
                    var result = D("ItemsReceived", received, "ItemsAccepted", accepted, "Result", accepted == sentCount); if (Merge(op, ((Graph)item.GetPointer()).RegisterResultAsSignal(handledKey, result))) return op; op.SetResult(result);
                    if (errors is Array array) { int index = 0; foreach (var error in array) Fail(op, "Application Insights error[" + index++ + "]: code=" + S(error, "code") + " message=" + S(error, "message")); } break;
                default:
                    Warn(op, "Unsupported Activity: " + activity); op.LogMessage("Information", " " + slot + "." + activity + " succeeded."); break;
            }
        }
        catch (Exception error) { Fail(op, "🔥 Exception in Satellite_AzureApplicationInsights.Invoke: " + error.Message); }
        return op;
    }
}
