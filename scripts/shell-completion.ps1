$projectBuildRoot = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..')).FullName
if (-not (Test-Path variable:global:ProjectBuildCompletionRoots)) {
    $global:ProjectBuildCompletionRoots = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )
}
$null = $global:ProjectBuildCompletionRoots.Add($projectBuildRoot)
Remove-Variable projectBuildRoot

Register-ArgumentCompleter -Native -CommandName 'build.ps1', './build.ps1', '.\build.ps1' -ScriptBlock {
    param($wordToComplete, $commandAst)

    $name = $commandAst.GetCommandName()
    if (-not $name) {
        return
    }
    $command = Get-Command -Name $name -CommandType ExternalScript -ErrorAction SilentlyContinue
    if (-not $command -or -not $global:ProjectBuildCompletionRoots.Contains((Split-Path -Parent $command.Path))) {
        return
    }

    $prefix = $wordToComplete.Trim("'").Trim('"')
    $query = @('--completion-list')
    if ($prefix) {
        $query += $prefix
    }
    & $command.Path @query 2>$null | ForEach-Object {
        [System.Management.Automation.CompletionResult]::new($_)
    }
}

Register-ArgumentCompleter -Native -CommandName 'debug.ps1', './debug.ps1', '.\debug.ps1', 'build-debug.ps1', './build-debug.ps1', '.\build-debug.ps1' -ScriptBlock {
    param($wordToComplete, $commandAst)

    $prefix = $wordToComplete.Trim("'").Trim('"')
    $flags = @(
        '--native', '--qemu-user', '--bare', '--system', '--arch', '--debug', '--debugger',
        '--sysroot', '--cpu', '--mode', '--qemu', '--accel', '--memory', '--graphics',
        '--connect', '--socket', '--gdb-port', '--profile', '--wsl', '--wsl-distro', '--wsl-dir',
        '-h', '--help'
    )
    $flags | Where-Object { $_ -like "$prefix*" } | ForEach-Object {
        [System.Management.Automation.CompletionResult]::new($_)
    }
}
