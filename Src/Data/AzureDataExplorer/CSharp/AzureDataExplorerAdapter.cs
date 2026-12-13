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
    public Signal Signal { get; } = SignalGraph.Signal.Start("Data_AzureDataExplorer");
    public AzureDataExplorerAdapter() : this(null, null, null) { }
    public AzureDataExplorerAdapter(DataBearerResolver bearerResolver, Func<HttpMessageHandler> handlerFactory, MappedDataInvocation mappedInvocation)
    {
        bearer = bearerResolver;
        handlers = handlerFactory ?? (() => new HttpClientHandler { AllowAutoRedirect = false });
        mapped = mappedInvocation;
    }
    public Signal Construct(object config)
    {
        var operation = SignalGraph.Signal.Start("Data_AzureDataExplorer.Construct");
        try
        {
            configuration = DataResourceRoutes.Normalize(config, "AzureDataExplorer");
            var jacket = SignalGraph.Signal.Start("Data_AzureDataExplorer.Jacket");
            jacket.SetResult(configuration);
            Signal.SetJacket(jacket);
            operation.SetResult(this);
        }
        catch
        {
            Fail(operation, "Could not construct AzureDataExplorer adapter.");
        }
        return operation;
    }
    public Signal Invoke(string slot, string activity, Signal conduction, object plan, Signal item)
    {
        var operation = SignalGraph.Signal.Start("Data_AzureDataExplorer.Invoke:" + slot + "." + activity, item);
        try
        {
            if (conduction == null)
            {
                return Fail(operation, "Null ConductionSignal passed to Data_AzureDataExplorer.Invoke().");
            }
            operation.SetJacket(conduction);
            if (string.IsNullOrEmpty(activity))
            {
                return operation.LogMessage(SignalLevel.Warning, "No Activity provided to Data_AzureDataExplorer.Invoke().");
            }
            string canonicalActivity = new[] { "Admin", "Query", "Write", "Delete" }.FirstOrDefault(s => s.Equals(activity, StringComparison.OrdinalIgnoreCase));
            if (canonicalActivity != null)
            {
                var result = Modern(plan, canonicalActivity);
                if (operation.MergeSignalAndVerifyFailure(result))
                {
                    return operation;
                }
                if (!result.HasResult())
                {
                    return Fail(operation, canonicalActivity + " completed without a result.");
                }
                operation.SetResult(result.GetResult());
                return operation;
            }
            var config = Get(plan, "Config");
            if (config == null)
            {
                operation.LogMessage(SignalLevel.Warning, "StorageQueue Config not found on Plan.Config (no fallback enabled).");
            }
            if (activity.Equals("WriteItem", StringComparison.OrdinalIgnoreCase))
            {
                if (config == null)
                {
                    return Fail(operation, "InvalidConfig");
                }
                foreach (string legacyField in new[] { "TableName", "MappingName", "ContentKey" })
                if (Has(config, legacyField))
                {
                    return Fail(operation, "Legacy Config." + legacyField + " is not supported; use Config.ADX." + legacyField + ".");
                }
                var adx = Get(config, "ADX");
                if (!Has(adx, "TableName") || !Has(adx, "MappingName"))
                {
                    return Fail(operation, "Legacy ADX path resolution failed.");
                }
                var acquiredRows = SignalPath.Resolve(source: item, path: "*.#." + S(adx, "ContentKey", "Content") + ".@", missingSeverity: SignalLevel.Critical);
                operation.MergeSignal(acquiredRows);
                if (acquiredRows.Failure()) return operation;
                var rows = acquiredRows.Result;
                if (rows is string json)
                {
                    rows = V.Parse(json);
                }
                string body = string.Join("\n", A(rows).Select(row => V.Json(row)));
                var clone = V.Clone(plan);
                var clonedConfig = Get(clone, "Config");
                string host = string.Join(" ", A(Get(configuration, "Addresses")).Select(Text));
                PathMembers.Set(source: clonedConfig, key: "Uri", value: host + "/v1/rest/ingest/" + S(configuration, "Resource") + "/" + S(adx, "TableName"));
                PathMembers.Set(source: clonedConfig, key: "Method", value: "Post");
                PathMembers.Set(source: clonedConfig, key: "Host", value: host);
                PathMembers.Set(source: clonedConfig, key: "CacheAccessToken", value: true);
                PathMembers.Set(source: clonedConfig, key: "Body", value: body);
                PathMembers.Set(source: clonedConfig, key: "Querystring", value: "?streamFormat=json&mappingName=" + S(adx, "MappingName"));
                if (mapped == null)
                {
                    throw new InvalidOperationException("Mapped REST invocation unavailable.");
                }
                var mappedResult = mapped("Condenser.Rest", "Get", conduction, clone, item);
                if (mappedResult == null)
                {
                    operation.LogMessage(SignalLevel.Critical, "Mapped REST invocation returned no Signal.");
                    return operation;
                }
                operation.MergeSignal(mappedResult);
                return operation;
            }
            if (activity.Equals("WriteBatch", StringComparison.OrdinalIgnoreCase))
            {
                var acquiredId = SignalPath.Resolve(source: item, path: "%.@.MessageId");
                operation.MergeSignal(acquiredId);
                if (acquiredId.Failure()) return operation;
                var acquiredReceipt = SignalPath.Resolve(source: item, path: "%.@.PopReceipt");
                operation.MergeSignal(acquiredReceipt);
                if (acquiredReceipt.Failure()) return operation;
                string messageId = Text(acquiredId.Result), popReceipt = Text(acquiredReceipt.Result);
                var clone = V.Clone(plan);
                string host = string.Join(" ", A(Get(configuration, "Addresses", 1)).Select(Text));
                PathMembers.Set(source: clone, key: "QueryString", value: "/" + messageId + "?popreceipt=" + Uri.EscapeDataString(popReceipt));
                PathMembers.Set(source: clone, key: "Uri", value: host + "/" + S(configuration, "Resource", "1"));
                PathMembers.Set(source: clone, key: "Host", value: host);
                PathMembers.Set(source: clone, key: "CacheAccessToken", value: true);
                if (mapped == null)
                {
                    throw new InvalidOperationException("Mapped REST invocation unavailable.");
                }
                var mappedResult = mapped("Condenser.Rest", "Delete", conduction, clone, item);
                if (mappedResult == null)
                {
                    operation.LogMessage(SignalLevel.Critical, "Mapped REST invocation returned no Signal.");
                    return operation;
                }
                if (operation.MergeSignalAndVerifyFailure(mappedResult))
                {
                    return operation;
                }
                var unresolved = SignalGraph.Signal.Start("StorageQueue.AckItem.Unresolved", item);
                operation.MergeSignal(unresolved);
                if (unresolved.Success())
                {
                    operation.SetResult(unresolved.GetResult(true));
                    operation.LogMessage(SignalLevel.Information, "✅ " + slot + "." + activity + " succeeded.");
                }
                else
                    operation.LogMessage(SignalLevel.Warning, slot + "." + activity + " did not succeed.");
                return operation;
            }
            return Fail(operation, "Unsupported Data AzureDataExplorer activity: " + activity);
        }
        catch (Exception error)
        {
            Fail(operation, "🔥 Exception in Data_AzureDataExplorer.Invoke: " + error.Message);
        }
        return operation;
    }
    Signal Modern(object plan, string activity)
    {
        var operation = SignalGraph.Signal.Start("Data_AzureDataExplorer." + activity);
        (string Uri, string Database, string Command) input;
        try
        {
            input = AdxContracts.Input(configuration, plan, activity);
        }
        catch (Exception e)
        {
            return Fail(operation, activity == "Admin" ? "ADX Admin " + e.Message + "." : "ADX " + activity + " InvalidInput.");
        }
        string requestId = "ADX" + activity + ";" + Guid.NewGuid().ToString("N"), token;
        try
        {
            var signal = bearer?.Invoke(plan, "https://api.kusto.windows.net");
            if (signal == null || !signal.Success() || !signal.HasResult() || signal.GetResult() is not string resolvedToken || string.IsNullOrWhiteSpace(resolvedToken))
            {
                throw new InvalidOperationException();
            }
            token = resolvedToken;
        }
        catch (Exception error)
        {
            return Fail(operation, "ADX " + activity + " TokenUnavailable; correlation " + requestId + ".");
        }
        string content;
        int status;
        try
        {
            using var handler = handlers() ?? throw new InvalidOperationException();
            using var client = new HttpClient(handler, false) { Timeout = TimeSpan.FromSeconds(30) };
            using var request = AdxContracts.Request(input.Uri, input.Database, input.Command, token, requestId);
            using var response = client.SendAsync(request).GetAwaiter().GetResult();
            status = (int)response.StatusCode;
            content = response.Content.ReadAsStringAsync().GetAwaiter().GetResult();
        }
        catch (Exception error)
        {
            return Fail(operation, "ADX " + activity + " OutcomeUnknown; correlation " + requestId + ".");
        }
        if (status < 200 || status >= 300)
        {
            if (activity == "Admin")
            {
                var parsed = V.Parse(content);
                var error = Get(parsed, "error");
                return Fail(operation, "ADX Admin HttpFailure; correlation " + requestId + ". (Message: " + S(error, "message") + ", Code: " + S(error, "code") + ", ActivityId: " + S(error, "activityId") + " , StatusCode: " + status + ")");
            }
            return Fail(operation, "ADX " + activity + " HttpFailure; correlation " + requestId + ".");
        }
        try
        {
            operation.SetResult(AdxContracts.Response(content, activity));
        }
        catch (Exception error)
        {
            return Fail(operation, "ADX " + activity + " ResponseFailure; correlation " + requestId + ".");
        }
        return operation;
    }
}
