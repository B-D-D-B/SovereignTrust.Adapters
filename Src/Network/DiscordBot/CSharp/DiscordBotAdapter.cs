using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using SignalGraph;
using SovereignTrust.Foundation.Wrappers.Adapters;
using V = SignalGraph.ValueData;
using static SovereignTrust.Adapters.Transport.TransportValues;

namespace SovereignTrust.Adapters.Transport;

public sealed class DiscordBotAdapter : IAdapterInvoker
{
    readonly MappedTransportInvocation mapped;
    object jacket;
    public Signal Signal { get; } = SignalGraph.Signal.Start("Network_DiscordBot");
    public DiscordBotAdapter(MappedTransportInvocation mapped)
    {
        this.mapped = mapped;
    }
    public Signal Construct(object configuration)
    {
        var operation = SignalGraph.Signal.Start("Network_DiscordBot.Construct");
        if (configuration == null)
        {
            return Fail(operation, "Cannot construct Network_DiscordBot — provided dictionary is null.");
        }
        jacket = configuration;
        Attach(Signal, jacket);
        operation.LogMessage(SignalLevel.Information, "Network_DiscordBot constructed successfully with provided jacket.");
        return operation;
    }
    public string[] SplitContent(string content, int maxLength)
    {
        if (string.IsNullOrEmpty(content))
        {
            return new[] { "" };
        }
        if (maxLength <= 0)
        {
            throw new ArgumentException("MaxLength must be greater than zero.");
        }
        var result = new List<string>();
        for (int offset = 0; offset < content.Length; offset += maxLength)
        {
            result.Add(content.Substring(offset, Math.Min(maxLength, content.Length - offset)));
        }
        return result.ToArray();
    }
    public Signal Invoke(string slot, string activity, Signal conduction, object plan, Signal item)
    {
        var operation = SignalGraph.Signal.Start("Network_DiscordBot.Invoke:" + slot + "." + activity, conduction);
        try
        {
            if (conduction == null)
            {
                return Fail(operation, "Null ConductionSignal passed to Network_DiscordBot.Invoke()");
            }
            if (string.IsNullOrEmpty(activity))
            {
                return Warn(operation, "No Activity provided to Network_DiscordBot.Invoke()");
            }
            var config = Get(plan, "Config");
            if (!V.Truth(config))
            {
                Warn(operation, "StorageNetwork Config not found on Plan.Config (no fallback enabled).");
            }
            var headers = D("Authorization", "Bot " + S(jacket, "Resource"), "User-Agent", "DiscordBot (https://sda.studio, 1.0) PowerShell/7");
            string messagesUri = null;
            if (new[] { "sendmessage", "sendfile", "readbatch" }.Contains(activity.ToLowerInvariant()))
            {
                var channel = Read(item, "@.Id");
                operation.MergeSignal(channel);
                if (channel.Failure()) return operation;
                messagesUri = Text(Get(jacket, "Addresses")) + "/channels/" + Text(channel.Result) + "/messages";
            }
            switch (activity.ToLowerInvariant())
            {
                case "sendmessage":
                case "sendfile":
                    var responses = new List<object>();
                    foreach (var chunk in activity.Equals("SendFile", StringComparison.OrdinalIgnoreCase) ? new[] { Text(Get(config, "Content")) } : SplitContent(Text(Get(config, "Content")), 2000))
                    {
                        var requestConfig = D("Method", "Post", "Headers", headers, "SkipBearerToken", true, "Uri", messagesUri);
                        if (activity.Equals("SendFile", StringComparison.OrdinalIgnoreCase))
                        {
                            var path = Get(config, "FullPath");
                            requestConfig["AttachmentPath"] = path;
                            requestConfig["Form"] = D("payload_json", Json(D("Content", chunk)), "files[0]", path);
                        }
                        else
                        {
                            requestConfig["Body"] = Json(D("content", chunk));
                        }
                        var response = Send(mapped, "Condenser.Rest", "Post", conduction, Plan(requestConfig), item);
                        if (Merge(operation, response))
                        {
                            return operation;
                        }
                        Append(responses, response.GetResult());
                    }
                    operation.SetResult(responses.ToArray());
                    break;
                case "readbatch":
                    var poll = Read(config, "PollUntilResponse", false, level: SignalLevel.Information);
                    operation.MergeSignal(poll);
                    if (poll.Failure()) return operation;
                    var pollUntilResponse = V.Truth(poll.Result);
                    var delay = Read(config, "PollingDelayMS", 5000, level: SignalLevel.Information);
                    operation.MergeSignal(delay);
                    if (delay.Failure()) return operation;
                    var pollingDelayMilliseconds = Int(delay.Result);
                    var limit = Read(config, "MessageLimit", 10, level: SignalLevel.Information);
                    operation.MergeSignal(limit);
                    if (limit.Failure()) return operation;
                    var messageLimit = limit.Result;
                    var reply = Read(plan, "Path", level: SignalLevel.Information);
                    operation.MergeSignal(reply);
                    if (reply.Failure()) return operation;
                    var replyPath = reply.Result;
                    while (true)
                    {
                        var response = Send(mapped, "Condenser.Rest", "Post", conduction, Plan(D("Method", "Get", "Headers", headers, "SkipBearerToken", true, "Uri", messagesUri + "?limit=" + Text(messageLimit))), item);
                        if (Merge(operation, response))
                        {
                            return operation;
                        }
                        if (replyPath != null)
                        {
                            var prior = Read(item, Text(replyPath), level: SignalLevel.Information);
                            operation.MergeSignal(prior);
                            if (prior.Failure()) return operation;
                            var priorMessageIds = Items(prior.Result).Select(v => Get(v, "id")).ToArray();
                            foreach (var message in Items(response.GetResult()))
                            {
                                var reference = SignalPath.Resolve(source: message, path: "message_reference.message_id", missingSeverity: SignalLevel.Information);
                                operation.MergeSignal(reference);
                                if (reference.Failure()) return operation;
                                var referencedMessageId = reference.Result;
                                if (reference.PathOutcome.ResolutionStatus == PathResolutionStatus.Found && priorMessageIds.Any(id => string.Equals(Text(id), Text(referencedMessageId), StringComparison.OrdinalIgnoreCase)))
                                {
                                    operation.SetResult(message);
                                    return operation;
                                }
                            }
                        }
                        if (pollUntilResponse)
                        {
                            Thread.Sleep(pollingDelayMilliseconds);
                        }
                        operation.SetResult(response.GetResult());
                        if (!pollUntilResponse)
                        {
                            break;
                        }
                    }
                    break;
                case "handlemessage":
                    var resolved = SignalPath.Resolve(source: item, path: S(plan, "Path"));
                    operation.MergeSignal(resolved);
                    if (resolved.Failure()) return operation;
                    var value = resolved.Result;
                    if (resolved.PathOutcome.ResolutionStatus == PathResolutionStatus.Found && value != null)
                    {
                        operation.SetResult(value);
                    }
                    break;
                default:
                    Warn(operation, "Unsupported Activity: " + activity);
                    break;
            }
        }
        catch (Exception error) { Fail(operation, "🔥 Exception in Network_DiscordBot.Invoke: " + error.Message); }
        return operation;
    }
}
