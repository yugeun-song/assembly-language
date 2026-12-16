# Build one target with build.ps1 and immediately start debugging with debug.ps1.
param()

$ErrorActionPreference = 'Stop'
$self = Split-Path -Leaf $PSCommandPath

function Show-Usage {
    Write-Output "usage: $self <preset> <target> [debug/run.py options ...]"
    Write-Output ''
    Write-Output 'Examples:'
    Write-Output "  .\$self x86_64-windows-clang x86_64/abi/standalone_main"
    Write-Output "  .\$self riscv64-linux-gcc riscv/rv64/abi/standalone_main --wsl-distro archlinux"
    Write-Output "  .\$self riscv64-linux-gcc riscv/rv64/abi/standalone_main --wsl-distro archlinux --gdb-port 1234"
}

if ($args.Count -eq 0 -or $args[0] -in @('-h', '--help')) {
    Show-Usage
    if ($args.Count -eq 0) {
        exit 1
    }
    exit 0
}

if ($args.Count -lt 2) {
    [Console]::Error.WriteLine("error: expected <preset> and <target>; see '$self -h'")
    exit 1
}

$preset = $args[0]
$target = $args[1]
if ($preset -notmatch '^[a-z0-9_]+-[a-z0-9_]+-(gcc|clang)$') {
    [Console]::Error.WriteLine("error: invalid preset '$preset' (expected <arch>-<os>-<gcc|clang>)")
    exit 1
}
if ($target -like '-*' -or $target -notmatch '^[A-Za-z0-9_+./-]+$') {
    [Console]::Error.WriteLine("error: invalid target '$target' (expected <dir>/<name>, e.g. x86_64/abi/standalone_main)")
    exit 1
}

$profile = 'debug'
$wslEnabled = $false
$wslDistro = ''
$wslDir = ''
$debugArgs = @()

$idx = 2
while ($idx -lt $args.Count) {
    $word = $args[$idx]
    if ($word -eq '--profile') {
        if ($idx + 1 -ge $args.Count) {
            [Console]::Error.WriteLine('error: --profile requires a value (debug, sanitize, release)')
            exit 1
        }
        $profile = $args[$idx + 1].ToLowerInvariant()
        $idx += 2
        continue
    }
    if ($word -like '--profile=*') {
        $profile = $word.Substring(10).ToLowerInvariant()
        $idx += 1
        continue
    }
    if ($word -eq '--wsl') {
        $wslEnabled = $true
        $debugArgs += $word
        $idx += 1
        continue
    }
    if ($word -eq '--wsl-distro') {
        if ($idx + 1 -ge $args.Count) {
            [Console]::Error.WriteLine('error: --wsl-distro requires a distribution name')
            exit 1
        }
        $wslEnabled = $true
        $wslDistro = $args[$idx + 1]
        $debugArgs += @($word, $wslDistro)
        $idx += 2
        continue
    }
    if ($word -like '--wsl-distro=*') {
        $wslEnabled = $true
        $wslDistro = $word.Substring(13)
        $debugArgs += $word
        $idx += 1
        continue
    }
    if ($word -eq '--wsl-dir') {
        if ($idx + 1 -ge $args.Count) {
            [Console]::Error.WriteLine('error: --wsl-dir requires a directory path')
            exit 1
        }
        $wslDir = $args[$idx + 1]
        $debugArgs += @($word, $wslDir)
        $idx += 2
        continue
    }
    if ($word -like '--wsl-dir=*') {
        $wslDir = $word.Substring(10)
        $debugArgs += $word
        $idx += 1
        continue
    }
    $debugArgs += $word
    $idx += 1
}

if ($profile -notin @('debug', 'sanitize', 'release')) {
    [Console]::Error.WriteLine("error: invalid profile '$profile' (expected debug, sanitize, or release)")
    exit 1
}
if ($wslDir -and -not $wslEnabled) {
    [Console]::Error.WriteLine('error: --wsl-dir requires --wsl or --wsl-distro')
    exit 1
}

$buildArgs = @($profile, $preset, "TARGET=$target")
if ($wslEnabled) {
    if ($wslDistro) {
        $buildArgs += "WSL=$wslDistro"
    } else {
        $buildArgs += 'WSL'
    }
}
if ($wslDir) {
    $buildArgs += "WSL_DIR=$wslDir"
}

& (Join-Path $PSScriptRoot 'build.ps1') @buildArgs
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

$suffix = if ($preset -like '*-windows-*') { '.exe' } else { '' }
$binary = "bin/$preset/$profile/$target$suffix"
if (-not $wslEnabled) {
    $binary = $binary.Replace('/', '\')
}

& (Join-Path $PSScriptRoot 'debug.ps1') @debugArgs $binary
exit $LASTEXITCODE
