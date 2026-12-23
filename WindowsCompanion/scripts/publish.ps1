param(
    [string]$Runtime = "win-x64",
    [string]$Configuration = "Release",
    [switch]$FrameworkDependent,
    [switch]$SkipTests
)

$ErrorActionPreference = "Stop"

$companionRoot = Split-Path -Parent $PSScriptRoot
$solutionPath = Join-Path $companionRoot "BTDevicesCompanion.sln"
$projectPath = Join-Path $companionRoot "src\BTDevicesCompanion\BTDevicesCompanion.csproj"
$publishRoot = Join-Path $companionRoot "publish"
$outputDir = Join-Path $publishRoot $Runtime

if (-not $SkipTests) {
    Write-Host "Running unit tests..." -ForegroundColor Cyan
    dotnet test $solutionPath -c $Configuration
    if ($LASTEXITCODE -ne 0) { throw "dotnet test failed with exit code $LASTEXITCODE" }
}

if (Test-Path $outputDir) {
    Remove-Item -Recurse -Force $outputDir
}
New-Item -ItemType Directory -Force -Path $outputDir | Out-Null

$selfContained = if ($FrameworkDependent) { "false" } else { "true" }
$variant = if ($FrameworkDependent) { "framework-dependent" } else { "standalone" }

Write-Host "Publishing BTDevicesCompanion ($Runtime, $variant, single-file)..." -ForegroundColor Cyan
dotnet publish $projectPath `
    -c $Configuration `
    -r $Runtime `
    --self-contained $selfContained `
    -p:PublishSingleFile=true `
    -p:EnableCompressionInSingleFile=true `
    -p:IncludeNativeLibrariesForSelfExtract=true `
    -p:DebugType=none `
    -p:DebugSymbols=false `
    -o $outputDir

if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed with exit code $LASTEXITCODE" }

$exePath = Join-Path $outputDir "BTDevicesCompanion.exe"
if (-not (Test-Path $exePath)) {
    throw "Expected single-file output not found at $exePath"
}

$zipName = "BTDevicesCompanion-$Runtime-$variant.zip"
$zipPath = Join-Path $publishRoot $zipName
if (Test-Path $zipPath) { Remove-Item -Force $zipPath }
Compress-Archive -Path (Join-Path $outputDir "*") -DestinationPath $zipPath

$exeHash = (Get-FileHash -Path $exePath -Algorithm SHA256).Hash.ToLowerInvariant()
$zipHash = (Get-FileHash -Path $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
$checksumPath = Join-Path $publishRoot "SHA256SUMS.txt"
@(
    "$exeHash  $Runtime/BTDevicesCompanion.exe"
    "$zipHash  $zipName"
) | Set-Content -Path $checksumPath -Encoding ascii

$exeSizeMB = [math]::Round((Get-Item $exePath).Length / 1MB, 2)
$zipSizeMB = [math]::Round((Get-Item $zipPath).Length / 1MB, 2)

Write-Host ""
Write-Host "Publish succeeded:" -ForegroundColor Green
Write-Host "  EXE : $exePath ($exeSizeMB MB)"
Write-Host "  ZIP : $zipPath ($zipSizeMB MB)"
Write-Host "  SHA : $checksumPath"
