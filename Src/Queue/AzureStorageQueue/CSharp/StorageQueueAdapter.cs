using System;
using System.Collections;
using System.Collections.Generic;
using System.Collections.Specialized;
using System.Linq;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using System.Xml;
using SignalGraph;
using SovereignTrust.Foundation.Wrappers.Adapters;
using V = SovereignTrust.Foundation.Utilities.Values.NativeValues;
using static SovereignTrust.Adapters.Transport.TransportValues;

namespace SovereignTrust.Adapters.Transport;
public sealed class StorageQueueAdapter : IAdapterInvoker
{
    readonly MappedTransportInvocation mapped;
    object jacket;
    public Signal Signal { get; } = SignalGraph.Signal.Start("Queue_AzureStorageQueue");
    public StorageQueueAdapter(MappedTransportInvocation mapped) { this.mapped = mapped; }
    public Signal Construct(object configuration)
    {
        var op = SignalGraph.Signal.Start("Queue_AzureStorageQueue.Construct");
        try { jacket = TransportResourceRoutes.Normalize(configuration, "AzureStorageQueue"); Attach(Signal, jacket); op.LogMessage("Information", "Queue_AzureStorageQueue constructed successfully with provided jacket."); }
        catch (Exception error) { Fail(op, "Queue jacket is invalid. " + error.Message); } return op;
    }
    public object ConvertKvpBlockToObject(string block)
    {
        block ??= ""; var values = new OrderedDictionary(StringComparer.OrdinalIgnoreCase); int position = 0;
        while (position < block.Length)
        {
            while (position < block.Length && (char.IsWhiteSpace(block[position]) || block[position] == ',')) position++;
            if (position >= block.Length) break;
            bool dash = block[position] == '-'; if (dash) position++; int start = position;
            while (position < block.Length && Regex.IsMatch(block[position].ToString(), "[A-Za-z0-9_.-]")) position++;
            if (position == start) throw new ArgumentException("Invalid filter parameter near '" + block[position..] + "'.");
            string key = block[start..position]; bool white = false;
            while (position < block.Length && char.IsWhiteSpace(block[position])) { white = true; position++; }
            if (position < block.Length && block[position] == '=') position++; else if (!dash || !white) throw new ArgumentException("Filter parameter '" + key + "' must use '" + key + "=value' or '-" + key + " value' syntax.");
            while (position < block.Length && char.IsWhiteSpace(block[position])) position++;
            if (position >= block.Length) throw new ArgumentException("Filter parameter '" + key + "' does not have a value.");
            string value;
            if (block[position] is '\'' or '"')
            {
                char quote = block[position++]; var builder = new StringBuilder(); bool closed = false;
                while (position < block.Length) { char ch = block[position]; if (ch == quote) { if (position + 1 < block.Length && block[position + 1] == quote) { builder.Append(quote); position += 2; continue; } closed = true; position++; break; } builder.Append(ch); position++; }
                if (!closed) throw new ArgumentException("Filter parameter '" + key + "' has an unterminated quoted value."); value = builder.ToString();
            }
            else
            {
                start = position;
                while (position < block.Length) { if (block[position] == ',') break; if (char.IsWhiteSpace(block[position])) { int next = position; while (next < block.Length && char.IsWhiteSpace(block[next])) next++; if (next < block.Length && block[next] == '-') break; } position++; }
                value = block[start..position].Trim();
            }
            if (string.IsNullOrWhiteSpace(value)) throw new ArgumentException("Filter parameter '" + key + "' does not have a value."); values[key] = value;
        }
        var result = new Dictionary<string, object>(StringComparer.Ordinal); foreach (DictionaryEntry entry in values) result.Add((string)entry.Key, entry.Value); return result;
    }
    public object ParsePathWithOptionalFilter(string path)
    {
        path = (path ?? "").Trim(); var match = Regex.Match(path, @"^(?<name>[^\[\]]+)\[(?<kvp>[^\]]*)\]$", RegexOptions.IgnoreCase);
        if (!match.Success) match = Regex.Match(path, @"^(?<name>[^()]+)\((?<kvp>[^)]*)\)$", RegexOptions.IgnoreCase);
        if (!match.Success) match = Regex.Match(path, @"^(?<name>\S+)\s+(?<kvp>(?:-[A-Za-z0-9_.-]+(?:\s+|=)|[A-Za-z0-9_.-]+\s*=).+)$", RegexOptions.IgnoreCase);
        return match.Success ? D("Path", match.Groups["name"].Value.Trim(), "Filters", new[] { ConvertKvpBlockToObject(match.Groups["kvp"].Value) }) : D("Path", path, "Filters", Array.Empty<object>());
    }
    static XmlDocument Xml(object response)
    {
        response = V.Unwrap(response); if (response is XmlDocument document) return document; if (response is XmlElement element) return element.OwnerDocument;
        if (response is string text) { if (text.Length > 0 && text[0] == '\uFEFF') text = text[1..]; var result = new XmlDocument(); result.LoadXml(text); return result; }
        throw new ArgumentException("Unsupported Queue XML response type: " + response?.GetType().FullName);
    }
    object RestPlan(object plan, string method = null, string suffix = "", string query = null)
    {
        var clone = Clone(plan); V.Write(clone, "Config.Uri", S(jacket, "Addresses") + "/" + S(jacket, "Resource") + suffix); V.Write(clone, "Config.Host", "https://storage.azure.com/"); V.Write(clone, "Config.CacheAccessToken", true); if (method != null) V.Write(clone, "Config.Method", method); if (query != null) V.Write(clone, "Config.QueryString", query); return clone;
    }
    public Signal Invoke(string slot, string activity, Signal conduction, object plan, Signal item)
    {
        var op = SignalGraph.Signal.Start("Queue_AzureStorageQueue.Invoke:" + slot + "." + activity, item);
        try
        {
            if (conduction == null) return Fail(op, "❌ Null ConductionSignal passed to Queue_AzureStorageQueue.Invoke()"); op.SetJacket(conduction);
            if (string.IsNullOrEmpty(activity)) return Warn(op, "No Activity provided to Queue_AzureStorageQueue.Invoke()");
            var config = Get(plan, "Config"); if (!V.Truth(config)) Warn(op, "StorageQueue Config not found on Plan.Config (no fallback enabled).");
            switch (activity.ToLowerInvariant())
            {
                case "peekbatch": return Invoke(slot, "ReadBatch", conduction, plan, item);
                case "readbatch":
                    var depth = Int(Get(config, "PeekDepth", 1)); var visibility = Int(Get(plan, "Visibilitytimeout", 10)); if (depth < 1 || depth > 32 || visibility < 1) return Fail(op, "Invalid ReadBatch depth or visibility timeout.");
                    var read = RestPlan(plan); V.Write(read, "Config.Querystring", "?numofmessages=" + depth + "&visibilitytimeout=" + visibility);
                    var response = Send(mapped, "Condenser.Rest", "Get", conduction, read, item); if (Merge(op, response)) return op; if (!response.HasResult()) return Fail(op, "ReadBatch returned no XML response.");
                    XmlDocument xml; try { xml = Xml(response.GetResult()); } catch (Exception error) { return Fail(op, "ReadBatch response is not valid XML: " + error.Message); }
                    var root = xml.SelectSingleNode("/QueueMessagesList"); if (root == null) return Fail(op, "ReadBatch response is not a QueueMessagesList.");
                    var messages = new List<object>(); foreach (XmlNode node in root.SelectNodes("QueueMessage")) { var id = node.SelectSingleNode("MessageId")?.InnerText ?? ""; var receipt = node.SelectSingleNode("PopReceipt")?.InnerText ?? ""; if (string.IsNullOrWhiteSpace(id) || string.IsNullOrWhiteSpace(receipt)) return Fail(op, "ReadBatch message identity is incomplete."); messages.Add(D("MessageId", id, "PopReceipt", receipt, "MessageText", node.SelectSingleNode("MessageText")?.InnerText ?? "")); } op.SetResult(messages.ToArray()); break;
                case "writeitem":
                    var content = Get(config, "MessageText"); string messageText;
                    if (content is Hashtable || V.IsMetadataObject(content)) messageText = Json(content); else { messageText = Text(content); if (string.IsNullOrWhiteSpace(messageText)) return Fail(op, "WriteItem requires Config.MessageText."); }
                    var write = RestPlan(plan, "Post"); V.Write(write, "Config.ContentType", "application/xml; charset=utf-8"); V.Write(write, "Config.Body", "<QueueMessage><MessageText>" + Convert.ToBase64String(Encoding.UTF8.GetBytes(messageText)) + "</MessageText></QueueMessage>");
                    var written = Send(mapped, "Condenser.Rest", "Post", conduction, write, item); if (Merge(op, written)) return op; if (!written.HasResult()) return Fail(op, "WriteItem returned no response.");
                    XmlDocument created; try { created = Xml(written.GetResult()); } catch (Exception error) { return Fail(op, "WriteItem response is not valid XML: " + error.Message); }
                    var message = created.SelectSingleNode("/QueueMessagesList/QueueMessage"); if (message?.SelectSingleNode("MessageId") == null || message.SelectSingleNode("PopReceipt") == null) return Fail(op, "WriteItem response did not contain message identity.");
                    var messageId = message.SelectSingleNode("MessageId").InnerText; var pop = message.SelectSingleNode("PopReceipt").InnerText; if (string.IsNullOrWhiteSpace(messageId) || string.IsNullOrWhiteSpace(pop)) return Fail(op, "WriteItem response message identity is empty."); op.SetResult(D("MessageId", messageId, "PopReceipt", pop)); break;
                case "ackitem":
                    var idValue = Has(config, "MessageId") ? Get(config, "MessageId") : Read(item, "%.@.MessageId"); var receiptValue = Has(config, "PopReceipt") ? Get(config, "PopReceipt") : Read(item, "%.@.PopReceipt");
                    var idText = Text(idValue); var receiptText = Text(receiptValue); if (string.IsNullOrWhiteSpace(idText) || string.IsNullOrWhiteSpace(receiptText)) return Fail(op, "AckItem requires MessageId and PopReceipt.");
                    var ack = Send(mapped, "Condenser.Rest", "Delete", conduction, RestPlan(plan, "Delete", "/" + idText, "?popreceipt=" + Uri.EscapeDataString(receiptText)), item); if (Merge(op, ack)) return op; op.SetResult(true); break;
                case "deferitem":
                    var msg = item?.HasResult() == true ? item.GetResult() : null;
                    if (!V.Truth(msg)) Warn(op, "DeferItem requires ItemSignal.Result to be the message object."); else if (!Has(msg, "MessageId") || !Has(msg, "PopReceipt")) Warn(op, "DeferItem requires MessageId + PopReceipt on message."); else Warn(op, "DeferItem not implemented yet (wire to Update-StorageQueueVisibilityApi).");
                    op.LogMessage("Information", " " + slot + "." + activity + " succeeded."); break;
                case "handlemessage": Handle(op, slot, conduction, plan, item, config); break;
                default: Warn(op, "Unsupported Activity: " + activity); op.LogMessage("Information", " " + slot + "." + activity + " succeeded."); break;
            }
        }
        catch (Exception error) { Fail(op, "🔥 Exception in Queue_AzureStorageQueue.Invoke: " + error.Message); }
        return op;
    }
    void Handle(Signal op, string slot, Signal conduction, object plan, Signal item, object config)
    {
        bool detail = false; if (Has(config, "ResultDetail")) { if (Get(config, "ResultDetail") is not bool b) { Fail(op, "Config.ResultDetail must be a native Boolean for HandleMessage."); return; } detail = b; }
        var raw = Read(item, "%.@.MessageText"); if (string.IsNullOrWhiteSpace(Text(raw))) raw = Get(config, "MessageText"); if (raw == null) { Fail(op, "HandleMessage requires message text in the item jacket or Config.MessageText."); return; }
        var text = Text(raw).Trim(); var decoded = text; try { var bytes = Convert.FromBase64String(text); if (Convert.ToBase64String(bytes).TrimEnd('=').Equals(text.TrimEnd('='), StringComparison.OrdinalIgnoreCase)) decoded = Encoding.UTF8.GetString(bytes); } catch (FormatException) { }
        var message = V.Parse(WebUtility.HtmlDecode(decoded)); var route = Text(Read(message, "@.data.options.0.name")); var reply = Text(Read(message, "@.data.options.0.value")); var channel = Text(Read(message, "@.channel.id"));
        if (detail && (!route.Equals("path", StringComparison.OrdinalIgnoreCase) || string.IsNullOrWhiteSpace(channel) || string.IsNullOrWhiteSpace(reply))) { Fail(op, "ResultDetail requires a path route with channel ID and reply path before session effects."); return; }
        var parts = reply.Split('.'); if (detail && (parts.Length < 2 || string.IsNullOrWhiteSpace(parts[0]) || string.IsNullOrWhiteSpace(parts[1]))) { Fail(op, "ResultDetail requires a container and resource in the path reply before session effects."); return; }
        if (!detail) op.SetResult(message); if (string.IsNullOrEmpty(route)) return;
        var sessionPlan = D("Adapter", "Session.System", "Path", "*.#." + channel, "Activity", "RequestOrRegister");
        var sessionItem = SignalGraph.Signal.Start("Queue_AzureStorageQueue.HandleItem." + item.Name, item); sessionItem.SetJacketResult(D("Id", channel, "Name", channel, "Title", Read(message, "@.channel.id -SignalLevel Warning"), "User", D("Id", Read(message, "@.member.user.id"), "Title", Read(message, "@.member.user.global_name"), "Name", Read(message, "@.member.user.username"))));
        var session = Send(mapped, "Session.System", "RequestOrRegister", conduction, sessionPlan, sessionItem);
        if (!route.Equals("path", StringComparison.OrdinalIgnoreCase)) return;
        if (Merge(op, session) || !session.HasResult()) { Fail(op, "HandleMessage path could not resolve a session."); return; } var nativeSession = session.GetResult(true); if (nativeSession == null) { Fail(op, "HandleMessage path returned an unusable session."); return; }
        if (!string.Equals(S(nativeSession, "Id"), channel, StringComparison.Ordinal)) { Fail(op, "HandleMessage path session identity did not match the channel."); return; }
        var mapping = D("Adapter", "Storage.Content", "Format", "Json", "Activity", "Read", "Key", "Plan", "HydrationPlan", "@", "Path", null, "Container", parts[0], "Resource", parts[1] + ".Json"); object value = null;
        if (parts.Length > 2) { var parsed = ParsePathWithOptionalFilter(string.Join(".", parts.Skip(2))); mapping["Path"] = Get(parsed, "Path"); var filters = Items(Get(parsed, "Filters")); if (filters.Length > 0) value = filters[0]; }
        var sent = SignalGraph.Signal.Start("Queue_AzureStorageQueue.HandleItem." + item.Name, item); sent.SetJacketResult(value);
        if (V.Truth(value)) { if (Merge(op, Mutations.AddPathToDictionary(sent, "*.#.Data", value))) return; if (Merge(op, Mutations.AddPathToDictionary(session, "*.#.Data", value))) return; } if (Merge(op, Mutations.AddPathToDictionary(sent, "*.#.Session", session))) return;
        var loaded = Send(mapped, "Condenser.Memory", "Generate", conduction, D("Steps", new object[] { mapping }), sent); if (Merge(op, loaded)) { Fail(op, "HandleMessage path plan load failed."); return; }
        var selected = Read(sent, "*.#.Plan"); if (selected is Signal selectedSignal) selected = selectedSignal.GetResult(true);
        if (selected == null || selected is string) { Fail(op, "HandleMessage path produced an unusable plan."); return; }
        if (string.IsNullOrWhiteSpace(S(selected, "Name")) || Get(selected, "Phases") is not IEnumerable || Get(selected, "Phases") is string) { Fail(op, "HandleMessage path plan lacks usable Name and Phases."); return; }
        var complete = Send(mapped, "Conduction.System", "Invoke", conduction, selected, session); if (Merge(op, complete)) { Fail(op, "HandleMessage path conduction failed."); return; }
        if (detail) op.SetResult(D("Route", "path", "SessionResolved", true, "PlanLoaded", true, "ConductionCompleted", true));
    }
}
