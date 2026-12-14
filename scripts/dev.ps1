# Installs what Windows lacks, then runs scripts\dev.py.
param([Parameter(Mandatory)][ValidateSet('start', 'test')][string]$Command)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot

function Install-Package([string]$Id, [string[]]$Options) {
    Write-Host "== Installing $Id"
    winget install --exact --id $Id @Options
    if ($LASTEXITCODE -ne 0) { throw "winget could not install $Id." }
    $env:Path = @(
        [Environment]::GetEnvironmentVariable('Path', 'Machine')
        [Environment]::GetEnvironmentVariable('Path', 'User')
        $env:Path
    ) -join ';'
}

function Find-Python {
    # The Microsoft Store placeholder writes to the error stream.
    $ErrorActionPreference = 'Continue'
    foreach ($candidate in Get-Command py, python, python3 -CommandType Application -All -ErrorAction SilentlyContinue) {
        & $candidate.Source -c 'import sys; sys.exit(sys.version_info < (3, 9))' 2>$null
        if ($LASTEXITCODE -eq 0) { return $candidate.Source }
    }
}

function Find-CppTools {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if (Test-Path $vswhere) {
        & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    }
}

$unlock = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' -ErrorAction SilentlyContinue
if ($unlock.AllowDevelopmentWithoutDevLicense -ne 1) {
    Start-Process 'ms-settings:developers'
    throw 'Flutter needs symbolic links: turn on Developer Mode in the window that opened, then run this command again.'
}

if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Install-Package Git.Git }

$python = Find-Python
if (-not $python) {
    Install-Package Python.Python.3.13
    $python = Find-Python
    if (-not $python) { throw 'Python was installed. Open a new terminal and run this command again.' }
}

if (-not (Get-Command npm -ErrorAction SilentlyContinue)) { Install-Package OpenJS.NodeJS.LTS }

# The tests need them too: the extension runtime loads the Visual C++ library.
if (-not (Find-CppTools)) {
    Install-Package Microsoft.VisualStudio.2022.BuildTools @(
        '--override', '--passive --wait --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended')
    if (-not (Find-CppTools)) {
        throw 'Add "Desktop development with C++" in the Visual Studio Installer, then run this command again.'
    }
}

& $python "$root\scripts\dev.py" $Command
exit $LASTEXITCODE
