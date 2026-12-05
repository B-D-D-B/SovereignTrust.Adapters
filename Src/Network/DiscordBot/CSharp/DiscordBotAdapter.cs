using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using SignalGraph;
using SovereignTrust.Foundation.Wrappers.Adapters;
using V = SovereignTrust.Foundation.Utilities.Values.NativeValues;
using static SovereignTrust.Adapters.Transport.TransportValues;

namespace SovereignTrust.Adapters.Transport;
public sealed class DiscordBotAdapter : IAdapterInvoker
{
    readonly MappedTransportInvocation mapped;
    object jacket;
    public Signal Signal { get; } = SignalGraph.Signal.Start("Network_DiscordBot");
    public DiscordBotAdapter(MappedTransportInvocation mapped) { this.mapped = mapped; }
    public Signal Construct(object configuration)
    {
        var op = SignalGraph.Signal.Start("Network_DiscordBot.Construct"); if (configuration == null) return Fail(op, "Cannot construct Network_DiscordBot — provided dictionary is null."); jacket = configuration; Attach(Signal, jacket); op.LogMessage("Information", "Network_DiscordBot constructed successfully with provided jacket."); return op;
    }
    public string[] SplitContent(string content, int maxLength)
    {
        if (string.IsNullOrEmpty(content)) return new[] { "" }; if (maxLength <= 0) throw new ArgumentException("MaxLength must be greater than zero.");
        var result = new List<string>(); for (int i = 0; i < content.Length; i += maxLength) result.Add(content.Substring(i, Math.Min(maxLength, content.Length - i))); return result.ToArray();
    }
    public Signal Invoke(string slot, string activity, Signal conduction, object plan, Signal item)
    {
        var op = SignalGraph.Signal.Start("Network_DiscordBot.Invoke:" + slot + "." + activity, conduction);
        try
        {
            if (conduction == null) return Fail(op, "Null ConductionSignal passed to Network_DiscordBot.Invoke()");
            if (string.IsNullOrEmpty(activity)) return Warn(op, "No Activity provided to Network_DiscordBot.Invoke()");
            var config = Get(plan, "Config"); if (!V.Truth(config)) Warn(op, "StorageNetwork Config not found on Plan.Config (no fallback enabled).");
            var headers = D("Authorization", "Bot " + S(jacket, "Resource"), "User-Agent", "DiscordBot (https://sda.studio, 1.0) PowerShell/7");
            var uri = Text(Get(jacket, "Addresses")) + "/channels/" + Text(Read(item, "@.Id")) + "/messages";
            switch (activity.ToLowerInvariant())
            {
                case "sendmessage":
                case "sendfile":
                    var responses = new List<object>();
                    foreach (var chunk in activity.Equals("SendFile", StringComparison.OrdinalIgnoreCase) ? new[] { Text(Get(config, "Content")) } : SplitContent(Text(Get(config, "Content")), 2000))
                    {
                        var rest = D("Method", "Post", "Headers", headers, "SkipBearerToken", true, "Uri", uri);
                        if (activity.Equals("SendFile", StringComparison.OrdinalIgnoreCase)) { var path = Get(config, "FullPath"); rest["AttachmentPath"] = path; rest["Form"] = D("payload_json", Json(D("Content", chunk)), "files[0]", path); }
                        else rest["Body"] = Json(D("content", chunk));
                        var response = Send(mapped, "Condenser.Rest", "Post", conduction, Plan(rest), item); if (Merge(op, response)) return op; Append(responses, response.GetResult());
                    }
                    op.SetResult(responses.ToArray()); break;
                case "readbatch":
                    var poll = V.Truth(Get(config, "PollUntilResponse", false)); var delay = Int(Get(config, "PollingDelayMS", 5000)); var limit = Get(config, "MessageLimit", 10); var replyPath = Get(plan, "Path");
                    while (true)
                    {
                        var response = Send(mapped, "Condenser.Rest", "Post", conduction, Plan(D("Method", "Get", "Headers", headers, "SkipBearerToken", true, "Uri", uri + "?limit=" + Text(limit))), item); if (Merge(op, response)) return op;
                        if (replyPath != null)
                        {
                            var ids = Items(Read(item, Text(replyPath))).Select(v => Get(v, "id")).ToArray();
                            foreach (var message in Items(response.GetResult())) if (V.TryRead(message, "message_reference.message_id", out var reply) && ids.Any(id => string.Equals(Text(id), Text(reply), StringComparison.OrdinalIgnoreCase))) { op.SetResult(message); return op; }
                        }
                        if (poll) Thread.Sleep(delay); op.SetResult(response.GetResult()); if (!poll) break;
                    }
                    break;
                case "handlemessage": if (V.TryRead(item, S(plan, "Path"), out var value) && value != null) op.SetResult(value); break;
                default: Warn(op, "Unsupported Activity: " + activity); break;
            }
        }
        catch (Exception error) { Fail(op, "🔥 Exception in Network_DiscordBot.Invoke: " + error.Message); }
        return op;
    }
}
