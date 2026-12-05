using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using SignalGraph;
using SovereignTrust.Foundation.Wrappers.Adapters;
using V = SovereignTrust.Foundation.Utilities.Values.NativeValues;
using static SovereignTrust.Adapters.Storage.StorageValues;

namespace SovereignTrust.Adapters.Storage;
public sealed class AzureKeyVaultAdapter : IAdapterInvoker
{
    readonly MappedStorageInvocation invoke;
    object jacket;
    public Signal Signal { get; } = SignalGraph.Signal.Start("Storage_AzureKeyVault");
    public AzureKeyVaultAdapter(MappedStorageInvocation invoke) { this.invoke = invoke; }
    public Signal Construct(object configuration)
    {
        var op = SignalGraph.Signal.Start("Storage_AzureKeyVault.Construct");
        try { jacket = StorageResourceRoutes.Normalize(configuration, "AzureKeyVault"); var context = SignalGraph.Signal.Start("Storage_AzureKeyVault.Jacket"); context.SetResult(jacket); Signal.SetJacket(context); }
        catch (Exception error) { Fail(op, "Error constructing Storage_AzureKeyVault: " + error.Message); }
        return op;
    }
    Uri Vault(bool list = false)
    {
        var addresses = V.Items(Get(jacket, "Addresses"));
        if (addresses.Length == 0 || !Uri.TryCreate(Text(addresses[0]), UriKind.Absolute, out var uri) || uri.Scheme != "https" || uri.AbsolutePath.Trim('/') != "" || !list && !Regex.IsMatch(uri.Host, "^[A-Za-z0-9-]+\\.vault\\.azure\\.net$", RegexOptions.IgnoreCase)) throw new ArgumentException("Invalid Key Vault address.");
        return uri;
    }
    public Signal Invoke(string slot, string activity, Signal conduction, object plan, Signal item)
    {
        var op = SignalGraph.Signal.Start("Storage_AzureKeyVault.Invoke:" + slot + "." + activity, item);
        try
        {
            if (conduction == null) return Fail(op, "Null ConductionSignal passed to Storage_AzureKeyVault.Invoke().");
            op.SetJacket(conduction);
            if (string.IsNullOrEmpty(activity)) return op.LogMessage("Warning", "No Activity provided to Storage_AzureKeyVault.Invoke().");
            var config = Get(plan, "Config");
            if (Has(config, "SourcePath", true) || Has(config, "TargetPath", true)) return Fail(op, "Key Vault storage does not support file transfer paths.");
            if (activity.Equals("List", StringComparison.OrdinalIgnoreCase)) return List(conduction, plan, item);
            var action = new[] { "Read", "Write", "Delete", "Exists" };
            if (!System.Linq.Enumerable.Contains(action, activity, StringComparer.OrdinalIgnoreCase)) return Fail(op, "Unsupported Key Vault storage activity.");
            var explicitPath = Has(config, "VirtualPath", true);
            var path = explicitPath ? S(config, "VirtualPath") : Has(plan, "VirtualPath", true) ? S(plan, "VirtualPath") : "/" + S(plan, "Resource");
            if (!explicitPath && !string.IsNullOrEmpty(S(plan, "Container"))) return Fail(op, "Key Vault storage Container must be empty.");
            var legacy = Regex.Match(path, @"^Storage\.Secrets\.Read\.([A-Za-z0-9-]+)$", RegexOptions.IgnoreCase);
            string name;
            if (legacy.Success)
            {
                if (!activity.Equals("Read", StringComparison.OrdinalIgnoreCase)) return Fail(op, "Key Vault legacy path activity disagrees with supplied activity.");
                name = legacy.Groups[1].Value;
            }
            else if (explicitPath) name = path;
            else { if (!path.StartsWith('/')) return Fail(op, "Key Vault mapped path must start with one slash."); name = path[1..]; }
            if (!Regex.IsMatch(name, "^[A-Za-z0-9-]{1,127}$")) return Fail(op, "Invalid Key Vault secret name or container.");
            var vault = Vault(); var host = vault.GetLeftPart(UriPartial.Authority);
            var request = D("Uri", host + "/secrets/" + name, "Host", host, "Method", "Get", "CacheAccessToken", true, "Querystring", "?api-version=7.4", "ReturnHttpStatus", true, "RedactDiagnostics", true);
            if (activity.Equals("Write", StringComparison.OrdinalIgnoreCase))
            {
                var content = Get(config, "Content");
                if (!Has(config, "Content", true) || content == null) return Fail(op, "Key Vault Write requires supported Content without file transfer paths.");
                if (content is byte[]) return Fail(op, "Key Vault Write does not accept binary Content.");
                if (content is not string && !Structured(content)) return Fail(op, "Key Vault Write Content type is unsupported.");
                var value = content is string text ? text : V.Json(content);
                if (Encoding.UTF8.GetByteCount(value) > 25600) return Fail(op, "Key Vault Write Content exceeds the secret size limit.");
                var body = D("value", value); var contentType = S(config, "ContentType");
                if (contentType.Length > 255) return Fail(op, "Key Vault ContentType is too long.");
                if (contentType.Length != 0) body["contentType"] = contentType;
                request["Method"] = "Put"; request["ContentType"] = "application/json; charset=utf-8"; request["Body"] = V.Json(body);
            }
            else if (activity.Equals("Delete", StringComparison.OrdinalIgnoreCase)) request["Method"] = "Delete";
            var responseSignal = Send(invoke, Text(request["Method"]), conduction, request, item);
            if (responseSignal == null || responseSignal.Failure() || !responseSignal.HasResult()) return Fail(op, "Key Vault request failed.");
            var envelope = responseSignal.GetResult(true); var status = Get(envelope, "StatusCode");
            if (status is not int code) return Fail(op, "Key Vault response status is invalid.");
            if (activity.Equals("Exists", StringComparison.OrdinalIgnoreCase) && code == 404) { op.SetResult(false); return op; }
            if (code != 200) return Fail(op, "Key Vault request returned an unsuccessful status.");
            var response = Get(envelope, "Response");
            if (response is string json && json.Length > 0) response = V.Parse(json);
            if (activity.Equals("Exists", StringComparison.OrdinalIgnoreCase)) op.SetResult(true);
            else if (activity.Equals("Read", StringComparison.OrdinalIgnoreCase))
            {
                if (Get(response, "value") is not string value) return Fail(op, "Key Vault Read response is invalid.");
                op.SetResult(value);
            }
            else if (activity.Equals("Write", StringComparison.OrdinalIgnoreCase))
            {
                if (!Uri.TryCreate(S(response, "id"), UriKind.Absolute, out var id) || id.Scheme != "https" || !id.Authority.Equals(vault.Authority, StringComparison.OrdinalIgnoreCase) || !Regex.IsMatch(id.AbsolutePath, "^/secrets/" + Regex.Escape(name) + "/[^/]+$", RegexOptions.IgnoreCase)) return Fail(op, "Key Vault Write response id is invalid.");
                op.SetResult(id.AbsoluteUri);
            }
            else
            {
                if (!Regex.IsMatch(S(response, "id"), "^" + Regex.Escape(host) + "/secrets/" + Regex.Escape(name) + "/", RegexOptions.IgnoreCase)) return Fail(op, "Key Vault Delete response is invalid.");
                op.SetResult(true);
            }
        }
        catch { Fail(op, "Key Vault storage activity failed."); }
        return op;
    }
    Signal List(Signal conduction, object plan, Signal item)
    {
        var op = SignalGraph.Signal.Start("Storage_AzureKeyVault.List", item);
        try
        {
            var config = Get(plan, "Config"); var type = ListType(config);
            if (type.Equals("Directory", StringComparison.OrdinalIgnoreCase)) { op.SetResult(D("Items", System.Array.Empty<object>(), "Count", 0)); return op; }
            var path = S(config, "VirtualPath"); if (string.IsNullOrWhiteSpace(path)) path = S(plan, "VirtualPath");
            var prefix = path.Trim('/') == "" ? "" : path;
            var vault = Vault(true); var host = vault.GetLeftPart(UriPartial.Authority);
            var uri = host + "/secrets?api-version=7.4"; var seen = new HashSet<string>(StringComparer.Ordinal); var items = new List<Dictionary<string, object>>();
            while (!string.IsNullOrEmpty(uri))
            {
                if (!seen.Add(uri)) return Fail(op, "Repeated Key Vault List continuation.");
                var response = Send(invoke, "Get", conduction, D("Uri", uri, "Host", host, "Method", "Get", "CacheAccessToken", true, "RedactDiagnostics", true), item);
                if (response == null || response.Failure() || !response.HasResult()) return Fail(op, "Key Vault List page failed.");
                var page = response.GetResult(true); if (page is string text) page = V.Parse(text);
                if (!Has(page, "value") || Get(page, "value") is not System.Array entries) return Fail(op, "Invalid Key Vault List response.");
                foreach (var entry in entries)
                {
                    if (string.IsNullOrWhiteSpace(S(entry, "id"))) return Fail(op, "Invalid Key Vault secret metadata.");
                    var id = new Uri(S(entry, "id"), UriKind.Absolute); var match = Regex.Match(id.AbsolutePath, "^/secrets/([^/]+)$", RegexOptions.IgnoreCase);
                    if (id.Scheme != "https" || !id.Authority.Equals(vault.Authority, StringComparison.OrdinalIgnoreCase) || !match.Success) return Fail(op, "Invalid Key Vault secret identifier.");
                    var name = Uri.UnescapeDataString(match.Groups[1].Value);
                    if (prefix.Length > 0 && !name.StartsWith(prefix, StringComparison.OrdinalIgnoreCase)) continue;
                    var updated = Get(Get(entry, "attributes"), "updated");
                    items.Add(D("FileName", name, "VirtualPath", name, "DateTime", updated == null ? null : DateTimeOffset.FromUnixTimeSeconds(Convert.ToInt64(updated)).UtcDateTime.ToString("o"), "Size", null));
                }
                uri = S(page, "nextLink");
                if (uri.Length != 0 && (!Uri.TryCreate(uri, UriKind.Absolute, out var next) || next.Scheme != "https" || !next.Authority.Equals(vault.Authority, StringComparison.OrdinalIgnoreCase) || !next.AbsolutePath.Equals("/secrets", StringComparison.OrdinalIgnoreCase))) return Fail(op, "Invalid Key Vault List nextLink.");
            }
            op.SetResult(ListResult(items, config));
        }
        catch { Fail(op, "Key Vault List failed."); }
        return op;
    }
}
