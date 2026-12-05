# Lifecycle native development tests

Selected native Foundation/Core021E/SG6D65 and the same SovereignTrust.Adapters assembly as the other eleven modules are required. Media is separate. Explicit upstream Foundation selection remains required; this is not packet-free production readiness.

Generate a new packet with New-LifecycleTestSelection.ps1 -AdapterRepositoryRoot <repository> -OutputPath <new-json>. Source/Thin entries take RepositoryRoot, SelectionPacket, Output and Family. Metadata Source/Verify also take ExpectedNativeSha256; Verify takes the newly produced SourceReceipt. Build Lifecycle.Tests.csproj Release offline. Direct executable arguments: <Session|Conduction|Next> reserved <output>. Load actual test assembly explicitly only when needed; cold import must not preload it.

SourceOracle.map.json records exact eight consumed .psm1/helper derivatives and native-type/caughtException spans. SourceBodyNativeCompat is scoped: literal PSObject Conduction Plan limitation, failed Action classification, P10 legacy parallel deferral remain. Session metadata proves plain already-loaded SMA/live references, not arbitrary ETS/getters/persistence.

Delivery uses only ColdSmoke/FixturePaths with explicit repository/selection/currentDLL/resource/output arguments. Full source/direct/thin entries are maintained for development, not repeated delivery checks. Historical FDA/E3C counterexamples, comparison/consumer/recovery scripts, bad-gate retraction/execution deviation and failed receipts remain in W6 history, not runtime dependencies.