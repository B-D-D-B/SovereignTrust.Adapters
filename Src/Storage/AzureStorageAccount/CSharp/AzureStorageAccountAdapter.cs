using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Xml;
using SignalGraph;
using SovereignTrust.Foundation.Wrappers.Adapters;
using V = SovereignTrust.Foundation.Utilities.Values.NativeValues;
using static SovereignTrust.Adapters.Storage.StorageValues;

namespace SovereignTrust.Adapters.Storage;
public sealed class AzureStorageAccountAdapter : IAdapterInvoker
{
    readonly MappedStorageInvocation invoke;
    object jacket;
    public Signal Signal { get; } = SignalGraph.Signal.Start("Storage_AzureStorageAccount");
    public AzureStorageAccountAdapter(MappedStorageInvocation invoke) { this.invoke = invoke; }
    public Signal Construct(object configuration)
    {
        var op = SignalGraph.Signal.Start("Storage_AzureStorageAccount.Construct");
        try { jacket = StorageResourceRoutes.Normalize(configuration, "AzureStorageAccount"); var context = SignalGraph.Signal.Start("Storage_AzureStorageAccount.Jacket"); context.SetResult(jacket); Signal.SetJacket(context); }
        catch (Exception error) { Fail(op, "Error constructing AzureStorageAccount: " + error.Message); }
        return op;
    }
    public Signal Invoke(string slot, string activity, Signal conduction, object plan, Signal item)
    {
        var op = SignalGraph.Signal.Start("Storage_AzureStorageAccount.Invoke:" + slot + "." + activity, item);
        try
        {
            if (conduction == null || item == null || plan == null) return Fail(op, "AzureStorageAccount requires ConductionSignal, ItemSignal and Plan.");
            var config = Get(plan, "Config"); var path = S(config, "VirtualPath"); if (string.IsNullOrWhiteSpace(path)) path = S(plan, "VirtualPath");
            if (string.IsNullOrWhiteSpace(path) && !string.Equals(activity, "List", StringComparison.OrdinalIgnoreCase)) return Fail(op, "The resolved storage virtual path is empty.");
            var addresses = V.Items(Get(jacket, "Addresses")).Select(Text).ToArray(); var resource = S(jacket, "Resource");
            if (addresses.Length == 0 || string.IsNullOrWhiteSpace(addresses[0])) return Fail(op, "No Azure Storage Account addresses were configured.");
            Signal result;
            switch ((activity ?? "").ToLowerInvariant())
            {
                case "write": result = Write(conduction, plan, item, path, resource, addresses); break;
                case "list": result = List(conduction, plan, item, path, resource, addresses); break;
                case "exists": result = Status(conduction, plan, item, path, resource, addresses, false); break;
                case "delete": result = Status(conduction, plan, item, path, resource, addresses, true); break;
                case "read":
                    result = Read(conduction, plan, item, path, resource, addresses);
                    if (result.Failure() && !Has(config, "TargetPath") && Get(config, "Content") is { } fallback)
                    {
                        if (V.Truth(Get(config, "SaveIfNew")))
                        {
                            var written = Write(conduction, plan, item, path, resource, addresses); op.MergeSignal(written);
                            if (written.Failure()) return op;
                        }
                        result.LogRecovery("Default Content Override");
                        result.SetResult(Structured(fallback) ? V.Json(fallback, true) : fallback);
                    }
                    break;
                default: return Fail(op, "Unsupported Azure Storage Account activity '" + activity + "'.");
            }
            op.MergeSignal(result);
            if (result.Success() && result.HasResult()) op.SetResult(result.GetResult(true));
        }
        catch (Exception error) { Fail(op, "Exception in AzureStorageAccount: " + error.Message); }
        return op;
    }
    Signal Write(Signal conduction, object plan, Signal item, string path, string resource, string[] addresses)
    {
        var op = SignalGraph.Signal.Start("Invoke-AzureStorageAccount_WriteObject:" + path, item);
        try
        {
            var config = Get(plan, "Config"); path = Suffix(path, S(config, "PathSuffix")).Replace('\\', '/').TrimStart('/');
            var source = S(config, "SourcePath"); if (!Has(config, "SourcePath") || Get(config, "SourcePath") == null) source = S(config, "SourthPath");
            var contentType = S(config, "ContentType"); var content = Get(config, "Content"); object body = null; string upload;
            if (content != null)
            {
                if (content is byte[]) { body = content; if (string.IsNullOrWhiteSpace(contentType)) contentType = "application/octet-stream"; }
                else if (Structured(content)) { body = V.Json(content, true); if (string.IsNullOrWhiteSpace(contentType)) contentType = "application/json; charset=utf-8"; }
                else { body = Text(content); if (string.IsNullOrWhiteSpace(contentType)) contentType = "text/plain; charset=utf-8"; }
                upload = "provided content";
            }
            else if (!string.IsNullOrWhiteSpace(source))
            {
                upload = Path.GetFullPath(source); if (!File.Exists(upload)) return Fail(op, "Source file does not exist: '" + upload + "'.");
                if (string.IsNullOrWhiteSpace(contentType)) contentType = "application/octet-stream";
            }
            else return Fail(op, "Azure blob write requires either Config.Content or Config.SourcePath.");
            foreach (var address in addresses.Where(a => !string.IsNullOrWhiteSpace(a)))
            {
                var host = address.TrimEnd('/'); var uri = host + "/" + resource + "/" + path;
                var request = (IDictionary)V.Clone(config ?? D());
                if (!string.IsNullOrWhiteSpace(source)) request["SourcePath"] = upload;
                request["Host"] = host; request["Uri"] = uri; request["Method"] = "Put";
                if (body != null && (body is byte[] || !string.IsNullOrWhiteSpace(Text(body)))) request["Body"] = body;
                request["Headers"] = D("x-ms-blob-type", "BlockBlob", "x-ms-version", "2023-11-03", "Content-Type", contentType);
                request["ContentType"] = contentType; request["CacheAccessToken"] = true;
                var response = Send(invoke, "Put", conduction, request, item);
                if (response == null) { op.LogMessage("Warning", "Azure REST adapter returned no signal."); continue; }
                op.MergeSignal(response);
                if (response.Success()) { op.SetResult(uri.Split('?')[0]); op.LogMessage("Information", "Wrote Azure blob from '" + upload + "'."); return op; }
            }
            Fail(op, "Could not write Azure blob to any configured address.");
        }
        catch (Exception error) { Fail(op, "Exception during Azure blob write: " + error.Message); }
        return op;
    }
    Signal Read(Signal conduction, object plan, Signal item, string path, string resource, string[] addresses)
    {
        var op = SignalGraph.Signal.Start("Invoke-AzureStorageAccount_ReadObject:" + path, item);
        try
        {
            var config = Get(plan, "Config"); var targetProvided = Has(config, "TargetPath"); var detail = Get(config, "ResultDetail");
            if (Has(config, "ResultDetail") && detail is not bool) return Fail(op, "Config.ResultDetail must be a native Boolean.");
            var detailed = detail is true;
            if (detailed && !targetProvided) return Fail(op, "Config.ResultDetail requires Config.TargetPath for Read.");
            var target = S(config, "TargetPath");
            if (targetProvided)
            {
                if (string.IsNullOrWhiteSpace(target) || !Path.IsPathFullyQualified(target) || target.Contains("::")) return Fail(op, "Config.TargetPath must be a nonempty absolute filesystem path.");
                if (V.Truth(Get(config, "ReturnHttpStatus"))) return Fail(op, "Config.TargetPath cannot be combined with ReturnHttpStatus.");
                target = Path.GetFullPath(target);
            }
            // The actual public module does not pass Config.PathSuffix to its Read helper.
            path = path.Replace('\\', '/').TrimStart('/');
            if (string.IsNullOrWhiteSpace(path)) return Fail(op, "Cannot read Azure blob because VirtualPath is empty.");
            foreach (var address in addresses.Where(a => !string.IsNullOrWhiteSpace(a)))
            {
                var request = D("Uri", address.TrimEnd('/') + "/" + resource + "/" + path, "Host", "https://storage.azure.com/", "Method", "Get", "Headers", D("x-ms-version", "2023-11-03"), "CacheAccessToken", true);
                if (targetProvided) request["TargetPath"] = target;
                var response = Send(invoke, "Get", conduction, request, item);
                if (response == null) throw new InvalidOperationException("Azure REST read returned no signal.");
                if (response.Success())
                {
                    op.MergeSignal(response);
                    if (response.HasResult())
                    {
                        var content = response.GetResult(true);
                        if (V.IsMetadataObject(content)) content = V.Json(content, true);
                        if (detailed)
                        {
                            if (!Text(content).Equals(target, StringComparison.OrdinalIgnoreCase)) throw new IOException("REST read returned a different Config.TargetPath.");
                            using var stream = File.Open(target, FileMode.Open, FileAccess.Read, FileShare.Read);
                            var before = new FileInfo(target); var length = stream.Length; var write = before.LastWriteTimeUtc; var created = before.CreationTimeUtc;
                            var hash = Convert.ToHexString(SHA256.HashData(stream)); var after = new FileInfo(target);
                            if (before.Length != length || after.Length != length || write != after.LastWriteTimeUtc || created != after.CreationTimeUtc) throw new IOException("Config.TargetPath changed while computing result detail.");
                            op.SetResult(D("TargetPath", target, "ByteLength", length, "Sha256", hash));
                        }
                        else op.SetResult(content);
                        return op;
                    }
                }
                if (!targetProvided) op.MergeSignal(response);
            }
            if (targetProvided) Fail(op, "Blob could not be downloaded to Config.TargetPath from any Azure Storage address.");
            else op.LogMessage(S(config, "SignalLevel", "Critical"), "Blob not found in any Azure Storage address.");
        }
        catch (Exception error) { Fail(op, "Exception during Azure blob read: " + error.Message); }
        return op;
    }
    Signal Status(Signal conduction, object plan, Signal item, string path, string resource, string[] addresses, bool delete)
    {
        var op = SignalGraph.Signal.Start("AzureStorageAccount." + (delete ? "Delete" : "Exists"), item);
        try
        {
            path = Suffix(path, S(Get(plan, "Config"), "PathSuffix")).Replace('\\', '/').TrimStart('/'); resource = resource.Trim('/');
            if (string.IsNullOrWhiteSpace(path) || string.IsNullOrWhiteSpace(resource)) return Fail(op, "Azure blob operation requires a path and Resource container.");
            foreach (var address in (delete ? addresses.Take(1) : addresses).Where(a => !string.IsNullOrWhiteSpace(a)))
            {
                var method = delete ? "Delete" : "Head";
                var response = Send(invoke, method, conduction, D("Uri", address.TrimEnd('/') + "/" + resource + "/" + EncodedPath(path), "Host", "https://storage.azure.com/", "Method", method, "Headers", D("x-ms-version", "2023-11-03"), "CacheAccessToken", true, "ReturnHttpStatus", true), item);
                if (response == null || response.Failure() || !response.HasResult()) { if (response != null) op.MergeSignal(response); return Fail(op, "Azure blob request failed."); }
                var value = response.GetResult(true); var status = Convert.ToInt32(Get(value, "StatusCode"));
                if (status == (delete ? 202 : 200)) { op.SetResult(true); return op; }
                if (status == 404 && S(Get(value, "Headers"), "x-ms-error-code").Equals("BlobNotFound", StringComparison.OrdinalIgnoreCase)) { if (delete) { op.SetResult(false); return op; } continue; }
                return Fail(op, "Azure blob request returned HTTP " + status + ".");
            }
            op.SetResult(false);
        }
        catch (Exception error) { Fail(op, "Azure blob request failed: " + error.Message); }
        return op;
    }
    Signal List(Signal conduction, object plan, Signal item, string path, string resource, string[] addresses)
    {
        var op = SignalGraph.Signal.Start("Invoke-AzureStorageAccount_ListObject:" + path, item);
        try
        {
            var config = Get(plan, "Config"); var type = ListType(config); var directory = type.Equals("Directory", StringComparison.OrdinalIgnoreCase);
            resource = resource.Trim('/'); if (resource.Length == 0 || string.IsNullOrWhiteSpace(addresses[0])) return Fail(op, "Azure storage List requires an address and Resource container.");
            var scope = path.Replace('\\', '/').Trim('/'); if (scope.Length != 0) scope += "/";
            var uri = addresses[0].TrimEnd('/') + "/" + Uri.EscapeDataString(resource) + "?restype=container&comp=list";
            if (scope.Length != 0) uri += "&prefix=" + Uri.EscapeDataString(scope); if (directory) uri += "&delimiter=%2F";
            var items = new List<Dictionary<string, object>>(); var markers = new HashSet<string>(StringComparer.Ordinal); var marker = "";
            do
            {
                var pageUri = uri + (marker.Length == 0 ? "" : "&marker=" + Uri.EscapeDataString(marker));
                var response = Send(invoke, "Get", conduction, D("Uri", pageUri, "Host", "https://storage.azure.com/", "Method", "Get", "Headers", D("x-ms-version", "2023-11-03", "Accept", "application/xml"), "CacheAccessToken", true), item);
                if (response == null || response.Failure() || !response.HasResult()) { if (response != null) op.MergeSignal(response); return Fail(op, "Azure storage List page failed."); }
                var raw = response.GetResult(true); var xml = raw as XmlDocument ?? new XmlDocument(); if (raw is not XmlDocument) xml.LoadXml(Text(raw));
                if (xml.DocumentElement?.LocalName != "EnumerationResults" || xml.SelectSingleNode("/EnumerationResults/Blobs") == null) return Fail(op, "Invalid Azure storage List XML.");
                foreach (XmlNode entry in xml.SelectNodes(directory ? "/EnumerationResults/Blobs/BlobPrefix" : "/EnumerationResults/Blobs/Blob"))
                {
                    var name = entry["Name"]?.InnerText ?? "";
                    if (name.Length == 0 || scope.Length != 0 && !name.StartsWith(scope, StringComparison.Ordinal) || directory && !name.EndsWith('/')) return Fail(op, "Invalid Azure storage blob name or directory prefix.");
                    object date = null, size = null;
                    if (!directory)
                    {
                        var dateText = entry["Properties"]?["Last-Modified"]?.InnerText; var sizeText = entry["Properties"]?["Content-Length"]?.InnerText;
                        if (!string.IsNullOrEmpty(dateText)) date = DateTimeOffset.Parse(dateText, CultureInfo.InvariantCulture).UtcDateTime.ToString("o");
                        if (!string.IsNullOrEmpty(sizeText)) { var length = long.Parse(sizeText, CultureInfo.InvariantCulture); if (length < 0) throw new FormatException("Negative blob size."); size = length; }
                    }
                    items.Add(D("FileName", name.TrimEnd('/').Split('/')[^1], "VirtualPath", name, "DateTime", date, "Size", size));
                }
                marker = xml.SelectSingleNode("/EnumerationResults/NextMarker")?.InnerText ?? "";
                if (marker.Length != 0 && !markers.Add(marker)) return Fail(op, "Repeated Azure storage List marker.");
            } while (marker.Length != 0);
            op.SetResult(ListResult(items, config));
        }
        catch (Exception error) { Fail(op, "Azure storage List failed: " + error.Message); }
        return op;
    }
}
