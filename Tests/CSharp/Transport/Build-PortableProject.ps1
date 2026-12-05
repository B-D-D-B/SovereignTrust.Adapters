param([Parameter(Mandatory)][string]$ProjectPath,[Parameter(Mandatory)][string]$DotnetPath,[Parameter(Mandatory)][string]$EmptyFeed,[Parameter(Mandatory)][string]$OutputRoot)
$ErrorActionPreference='Stop';[void][IO.Directory]::CreateDirectory($OutputRoot)
$project=[IO.Path]::GetFullPath($ProjectPath)
& $DotnetPath restore $project --source $EmptyFeed --ignore-failed-sources -p:NuGetAudit=false
if($LASTEXITCODE-ne0){throw 'Offline restore failed'}
& $DotnetPath build $project --no-restore -c Release -p:UseSharedCompilation=false -p:BuildProjectReferences=false -v:normal
if($LASTEXITCODE-ne0){throw 'Portable build failed'}
@{Project=$project;ProjectSha256=(Get-FileHash -LiteralPath $project).Hash;Dotnet=$DotnetPath;DotnetSha256=(Get-FileHash -LiteralPath $DotnetPath).Hash;RestoreExit=0;BuildExit=0;BusinessCases=0}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $OutputRoot 'result.json') -Encoding utf8