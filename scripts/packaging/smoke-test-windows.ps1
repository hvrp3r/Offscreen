# Installs the setup from dist\, checks the core answers and the TV client stays up, then uninstalls.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$setup = Get-ChildItem "$root\dist\*-setup.exe" | Select-Object -First 1
$target = Join-Path ([IO.Path]::GetTempPath()) "offscreen-smoke-$PID"

$install = Start-Process $setup.FullName -Wait -PassThru `
    -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', "/DIR=`"$target`""
if ($install.ExitCode -ne 0) { throw "The installer failed with exit code $($install.ExitCode)." }

$env:OFFSCREEN_DATADIR = "$target-data"
$core = Start-Process "$target\core\offscreen-core.exe" -WorkingDirectory "$target\core" -PassThru -NoNewWindow
try {
    $health = $null
    foreach ($attempt in 1..20) {
        try { $health = Invoke-RestMethod http://127.0.0.1:8420/api/v1/health; break }
        catch { Start-Sleep -Seconds 1 }
    }
    if (-not $health) { throw 'The core did not answer.' }
    $health | ConvertTo-Json -Compress
    # Loading it needs the native extension runtime and its libraries.
    $sources = Invoke-RestMethod http://127.0.0.1:8420/api/v1/content
    if ($sources.id -notcontains 'org.offscreen.internet-archive') { throw 'The bundled extension did not load.' }

    $media = "$root\clients\apps\tv\integration_test\media\sample.mp4"
    $tv = Start-Process "$target\tv\offscreen_tv.exe" -ArgumentList "`"$media`"" -PassThru
    Start-Sleep -Seconds 20
    if ($tv.HasExited) { throw "The TV client exited on its own with code $($tv.ExitCode)." }
    Stop-Process -Id $tv.Id -Force
}
finally {
    Stop-Process -Id $core.Id -Force
}

Start-Process "$target\unins000.exe" -Wait -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES'
