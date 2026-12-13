# Native Transport offline tests
ApplicationInsightsAdapter also implements Foundation ISignalLogSink. PrepareLogging
captures its constructed normalized HTTPS destination/instrumentation key without
sending. A caller-supplied LoggingTransport is non-owning and selected before
preparation; default HTTP transport is adapter-owned. EmitBatchAsync sends at most
16 sanitized MessageData records and requires complete accepted ingestion counts.
Existing plan/token activities keep their callback contracts and share receipt
validation. The Conductor [logging tests](../../../../SovereignTrust.Conductor/Tests/Hosting/NativeSignalLoggingTests.cs)
exercise the actual selected adapter using recording HTTP handlers for resource
rejection, fanout, receipt failures, queue overflow, cancellation and deferred
disposal. No live ingestion or backend durable-delivery acceptance is claimed.
These modules require an explicitly selected native Foundation with SG3.0.1-idict.1 (assembly3.0.0.0). This is not packet-free Foundation/production-host acceptance. The owned versioned Foundation.Selected closure preserves the public manifest loader and exact inventory; historical Foundation.Native/SignalGraph.dll remains untouched and is not the normal reference.

Explicit test setup: invoke New-TransportTestSelection.ps1 with AdapterRepositoryRoot and a fresh OutputPath, then use that generated path as FoundationSelectionPacket in the regular maintained test commands. Module startup never invokes this utility or requires a test GuardManifest/hash protocol. Qualify-TransportDependency.ps1 exercises public negative/import/origin proofs in a cold owned process.

Build native and3test projects offline; properties resolve source-relative Core/SDK paths through MSBuild GetFullPath and the versioned SG reference. All8module assets must be populated from the actual same build before cold tests; no adapter/test DLL preloading. TransportFamily tests use owned recording public boundaries and tiny fixtures, not HTTP/provider acceptance. Same-assembly Storage/Data helpers are affected regressions. Use explicit fresh OutputRoot/ReceiptRoot/GuardManifest/ExpectedAdapterHash args where declared; inspection and wronghash/origin tests are deliberate fixture APIs only.

Source.Transport.Tests and QueueEnvelope Lane Source remain maintained for reproduction. source-map records qualified source observations reused by delivery; Compare.Transport may take explicit SourceReceiptRoot. Preserve strict object-order-only comparison and the exact proven per-lane SendFile attachment roles/bytes; no arbitrary string normalization. Queue PeekBatch consumes ReadBatch; DeferItem remains warning/no-update. Satellite has5actual selectors. Original PS, live provider, host deployment/default selection and global changes are outside this acceptance.
