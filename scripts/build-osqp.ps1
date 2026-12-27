# Build the OSQP shared library from source into lib/windows-amd64/.
# Requires: Visual Studio Build Tools (MSVC x64), cmake, tar, curl.
# Usage: .\scripts\build-osqp.ps1
# Env: DEST_DIR (optional)
#
# Two source archives are fetched, both from the official upstream
# repositories, and each is checked against a pinned SHA-256 before it is
# unpacked: OSQP at its release tag, and QDLDL at the tag OSQP's own build
# names (OSQP's CMake would otherwise clone it with git during the build).
# Nothing else is downloaded: the build runs with FetchContent disconnected.
# To move to another release change the versions and the hashes together,
# here and in build-osqp.sh.
$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$OsqpVersion = "1.0.0"
$OsqpSha256 = "dd6a1c2e7e921485697d5e7cdeeb043c712526c395b3700601f51d472a7d8e48"
$QdldlVersion = "0.1.8"
$QdldlSha256 = "ecf113fd6ad8714f16289eb4d5f4d8b27842b6775b978c39def5913f983f6daa"
$Os = "windows"
$Arch = "amd64"
$Out = if ($env:DEST_DIR) { $env:DEST_DIR } else { Join-Path $Root "lib\$Os-$Arch" }
$Build = Join-Path $Root "build\osqp-$OsqpVersion-$Os-$Arch"
$OsqpTgz = Join-Path $Root "build\osqp-$OsqpVersion.tar.gz"
$QdldlTgz = Join-Path $Root "build\qdldl-$QdldlVersion.tar.gz"
$OsqpUrl = "https://github.com/osqp/osqp/archive/refs/tags/v$OsqpVersion.tar.gz"
$QdldlUrl = "https://github.com/osqp/qdldl/archive/refs/tags/v$QdldlVersion.tar.gz"

New-Item -ItemType Directory -Force -Path (Join-Path $Root "build") | Out-Null

function Get-Pinned([string]$Url, [string]$File, [string]$Sha256) {
  if (-not (Test-Path $File)) {
    Write-Host "==> download $Url"
    Invoke-WebRequest -Uri $Url -OutFile $File
  }
  $got = (Get-FileHash -Path $File -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($got -ne $Sha256) {
    Remove-Item -Force $File
    throw "SHA-256 mismatch for $Url`n  expected $Sha256`n  got      $got`nThe file was deleted; nothing was unpacked."
  }
  Write-Host "==> sha256 ok: $(Split-Path -Leaf $File) ($((Get-Item $File).Length) bytes)"
}

Get-Pinned $OsqpUrl $OsqpTgz $OsqpSha256
Get-Pinned $QdldlUrl $QdldlTgz $QdldlSha256

if (Test-Path $Build) { Remove-Item -Recurse -Force $Build }
$Src = Join-Path $Build "src"
$QdldlSrc = Join-Path $Build "qdldl"
New-Item -ItemType Directory -Force -Path $Src, $QdldlSrc | Out-Null
# Windows' own bsdtar: a GNU tar earlier on PATH reads "D:" as a remote host.
$tar = Join-Path $env:SystemRoot "System32\tar.exe"
if (-not (Test-Path $tar)) { $tar = "tar" }
& $tar -xzf $OsqpTgz -C $Src --strip-components=1
if ($LASTEXITCODE -ne 0) { throw "tar failed: $OsqpTgz" }
& $tar -xzf $QdldlTgz -C $QdldlSrc --strip-components=1
if ($LASTEXITCODE -ne 0) { throw "tar failed: $QdldlTgz" }

# MSVC x64 environment. Without it cmake may pick another compiler on PATH
# (a MinGW gcc), whose DLL needs libgcc DLLs at run time.
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (Test-Path $vswhere) {
  $vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 `
    -property installationPath
  if ($vsPath) {
    $devCmd = Join-Path $vsPath "Common7\Tools\VsDevCmd.bat"
    if (Test-Path $devCmd) {
      Write-Host "==> enter VS x64 env via VsDevCmd.bat"
      cmd /c "`"$devCmd`" -arch=amd64 -host_arch=amd64 && set" | ForEach-Object {
        if ($_ -match '^(.*?)=(.*)$') { Set-Item -Path "env:$($matches[1])" -Value $matches[2] }
      }
    }
  }
}

if (-not (Get-Command cmake -ErrorAction SilentlyContinue)) { throw "cmake not found" }
if (-not (Get-Command cl -ErrorAction SilentlyContinue)) { throw "cl.exe (MSVC) not found: install the Visual Studio Build Tools C++ workload" }

$Prefix = Join-Path $Build "prefix"
$CmakeBuild = Join-Path $Build "build"

# Ninja (shipped with the Build Tools) compiles in parallel with cl.exe; without
# it the default Visual Studio generator is used, with /MP for the same effect.
$generator = @()
if (Get-Command ninja -ErrorAction SilentlyContinue) {
  $generator = @("-G", "Ninja", "-DCMAKE_C_COMPILER=cl", "-DCMAKE_CXX_COMPILER=cl")
} else {
  $generator = @("-A", "x64")
  $env:CL = "/MP $($env:CL)"
}

cmake "-DSRC=$($Src -replace '\\', '/')" -P (Join-Path $PSScriptRoot "quiet-osqp.cmake")
if ($LASTEXITCODE -ne 0) { throw "quiet-osqp.cmake failed" }
Write-Host "==> cmake/build OSQP $OsqpVersion -> $Out"
# Static C runtime (/MT): the DLL then needs no vcruntime140 DLL, which a clean
# Windows does not have. The options are the same on every platform: the
# built-in algebra (QDLDL and AMD compiled in, one library file), doubles,
# 64-bit OSQPInt (upstream's default), no Ctrl-C handler (a Lisp image has its
# own), no code generation, no demo, no tests.
cmake -S $Src -B $CmakeBuild @generator `
  -DCMAKE_BUILD_TYPE=Release `
  -DCMAKE_INSTALL_PREFIX="$Prefix" `
  -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded `
  -DFETCHCONTENT_FULLY_DISCONNECTED=ON `
  -DFETCHCONTENT_SOURCE_DIR_QDLDL="$QdldlSrc" `
  -DOSQP_BUILD_SHARED_LIB=ON `
  -DOSQP_BUILD_STATIC_LIB=OFF `
  -DOSQP_BUILD_DEMO_EXE=OFF `
  -DOSQP_BUILD_UNITTESTS=OFF `
  -DOSQP_ALGEBRA_BACKEND=builtin `
  -DOSQP_USE_FLOAT=OFF `
  -DOSQP_USE_LONG=ON `
  -DOSQP_ENABLE_PRINTING=ON `
  -DOSQP_ENABLE_PROFILING=ON `
  -DOSQP_ENABLE_INTERRUPT=OFF `
  -DOSQP_CODEGEN=OFF
if ($LASTEXITCODE -ne 0) { throw "cmake configure failed" }
$cache = Get-Content (Join-Path $CmakeBuild "CMakeCache.txt")
$cc = ($cache | Select-String '^CMAKE_C_COMPILER:' | Select-Object -First 1).Line
Write-Host "==> $cc"
if ($cc -notmatch '(?i)[\\/=]cl(\.exe)?$') { throw "not the MSVC compiler: $cc" }
cmake --build $CmakeBuild --config Release -j
if ($LASTEXITCODE -ne 0) { throw "cmake build failed" }
cmake --install $CmakeBuild --config Release
if ($LASTEXITCODE -ne 0) { throw "cmake install failed" }

Write-Host "==> stage DLL into $Out"
if (Test-Path $Out) { Remove-Item -Recurse -Force $Out }
New-Item -ItemType Directory -Force -Path $Out | Out-Null

$search = @(
  (Join-Path $Prefix "bin"),
  (Join-Path $Prefix "lib"),
  (Join-Path $CmakeBuild "out"),
  (Join-Path $CmakeBuild "bin"),
  (Join-Path $CmakeBuild "Release"),
  $CmakeBuild
)
$names = @("osqp.dll", "libosqp.dll")
$copied = $false
foreach ($dir in $search) {
  if (-not (Test-Path $dir)) { continue }
  foreach ($name in $names) {
    $src = Join-Path $dir $name
    if (Test-Path $src) {
      Copy-Item $src (Join-Path $Out "osqp.dll") -Force
      $copied = $true
      Write-Host "  copied $src -> osqp.dll"
      break
    }
  }
  if ($copied) { break }
}

if (-not $copied) {
  Get-ChildItem -Recurse $Prefix -Filter *.dll -ErrorAction SilentlyContinue | Format-Table FullName
  Get-ChildItem -Recurse $CmakeBuild -Filter *.dll -ErrorAction SilentlyContinue | Format-Table FullName
  throw "osqp.dll not found under $Prefix"
}

# The DLL must stand alone: report what it imports, refuse a dynamic C runtime.
if (Get-Command dumpbin -ErrorAction SilentlyContinue) {
  $deps = @(& dumpbin /nologo /dependents (Join-Path $Out "osqp.dll") | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '(?i)\.dll$' -and $_ -notmatch '(?i)^Dump of file' })
  Write-Host "==> imports: $($deps -join ', ')"
  $bad = @($deps | Where-Object { $_ -match '(?i)^(vcruntime|msvcp|vcomp|concrt|ucrtbase|api-ms-win-crt|libstdc|libgcc|libwinpthread)' })
  if ($bad.Count) { throw "osqp.dll needs runtime DLLs a clean Windows lacks: $($bad -join ', ')" }
}

Write-Host "==> staged:"
Get-ChildItem $Out | Format-Table Name, Length
Write-Host "OK: OSQP $OsqpVersion -> $Os/$Arch"
