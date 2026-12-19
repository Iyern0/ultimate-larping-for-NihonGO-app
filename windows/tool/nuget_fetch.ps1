$ErrorActionPreference = 'Stop'

# Minimal NuGet installer shim for CMake Fetch/plugin packages (avoids legacy
# nuget.exe failing when %LOCALAPPDATA%\NuGet\Migrations is not writable).
$cmd = if ($args.Count -gt 0) { $args[0] } else { '' }
if ($cmd -ne 'install' -or $args.Count -lt 2) {
  throw "Unsupported nuget_fetch invocation: $($args -join ' ')"
}

$pkg = $args[1]
$ver = ''
$excludeVersion = $false
$outDir = (Get-Location).Path

for ($i = 2; $i -lt $args.Count; $i++) {
  switch ($args[$i]) {
    '-Version' {
      if ($i + 1 -ge $args.Count) { throw 'Missing value for -Version' }
      $ver = $args[++$i]
    }
    '-OutputDirectory' {
      if ($i + 1 -ge $args.Count) { throw 'Missing value for -OutputDirectory' }
      $outDir = $args[++$i]
    }
    '-ExcludeVersion' {
      $excludeVersion = $true
    }
  }
}

if ([string]::IsNullOrWhiteSpace($ver)) {
  throw "Missing -Version for NuGet package $pkg"
}

$destName = if ($excludeVersion) { $pkg } else { "$pkg.$ver" }
$dest = Join-Path $outDir $destName
$targets = Join-Path $dest "build\native\$pkg.targets"

if (Test-Path -LiteralPath $targets) {
  Write-Output "Cached NuGet package ready: $dest"
  exit 0
}

New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$zipPath = Join-Path $outDir "$pkg.$ver.nupkg.zip"
$url = "https://www.nuget.org/api/v2/package/$pkg/$ver"

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Write-Output "Fetching $url -> $dest"
Invoke-WebRequest -Uri $url -OutFile $zipPath -UseBasicParsing -TimeoutSec 60

if (Test-Path -LiteralPath $dest) {
  Remove-Item -LiteralPath $dest -Recurse -Force
}
Expand-Archive -LiteralPath $zipPath -DestinationPath $dest -Force
Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue

if (-not (Test-Path -LiteralPath $targets)) {
  throw "Extracted NuGet package is missing $targets"
}

Write-Output "Installed $pkg $ver into $dest"
exit 0
