# Debug a built binary using scripts/run.py (Windows PATH first; WSL only when --wsl/--wsl-distro is passed).
param()

$ErrorActionPreference = 'Stop'
$self = Split-Path -Leaf $PSCommandPath

if ($args.Count -eq 0 -or $args -contains '-h' -or $args -contains '--help') {
    Write-Output "usage: $self [run.py options ...] <binary>"
    Write-Output ''
    Write-Output 'Examples:'
    Write-Output "  .\$self bin\x86_64-windows-clang\debug\x86_64\abi\standalone_main.exe"
    Write-Output "  .\$self --wsl-distro archlinux bin/riscv64-linux-gcc/debug/riscv/rv64/abi/standalone_main"
    Write-Output "  .\$self --wsl-distro archlinux --gdb-port 1234 bin/riscv64-linux-gcc/debug/riscv/rv64/abi/standalone_main"
    if ($args.Count -eq 0) {
        exit 1
    }
    exit 0
}

$python = (Get-Command python, python3 -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1).Source
if (-not $python) {
    [Console]::Error.WriteLine('error: python is not on PATH; install Python 3')
    exit 1
}

$hasDebugMode = $false
foreach ($arg in $args) {
    if ($arg -in @('--debug', '--gdb-port', '--socket') -or
        $arg -like '--gdb-port=*' -or
        $arg -like '--socket=*') {
        $hasDebugMode = $true
        break
    }
}

$runScript = Join-Path $PSScriptRoot 'scripts\run.py'
$forward = @()
if (-not $hasDebugMode) {
    $forward += '--debug'
}
$forward += $args

& $python $runScript @forward
exit $LASTEXITCODE
