# Builds the core archive and the installer (TV client and core) into dist\.
param([Parameter(Mandatory)][string]$Version)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$dist = "$root\dist"
$stage = Join-Path ([IO.Path]::GetTempPath()) "offscreen-package-$PID"
$visualStudioInstaller = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer"
# Native ahead-of-time compilation calls vswhere.exe by name.
$env:PATH += ";$visualStudioInstaller"

function Assert-Success {
    if ($LASTEXITCODE -ne 0) { throw "A command failed with exit code $LASTEXITCODE." }
}

New-Item -ItemType Directory -Force $dist, "$stage\tv" | Out-Null
try {
    # Resolving the whole workspace also generates the translations.
    Push-Location "$root\clients"
    flutter pub get
    Assert-Success
    Pop-Location

    Push-Location "$root\clients\apps\tv"
    flutter build windows --release --build-name ($Version -split '-')[0]
    Assert-Success
    Pop-Location

    # Git for Windows: a plain "bash" can be the one of WSL.
    & (Join-Path (git --exec-path) '..\..\..\bin\bash.exe') "$root\scripts\extensions.sh" build
    Assert-Success

    dotnet publish "$root\core\src\Offscreen.Host" -c Release -r win-x64 -p:Version=$Version -o "$stage\core"
    Assert-Success
    Remove-Item "$stage\core\*.pdb", "$stage\core\*.staticwebassets.*", "$stage\core\appsettings.Development.json"

    Copy-Item "$root\clients\apps\tv\build\windows\x64\runner\Release\*" "$stage\tv" -Recurse
    $visualStudio = & "$visualStudioInstaller\vswhere.exe" -latest -products * -property installationPath
    $runtime = Get-ChildItem "$visualStudio\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory |
        Select-Object -Last 1
    foreach ($library in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
        Copy-Item (Join-Path $runtime.FullName $library) "$stage\tv"
    }
    # The extension runtime of the core, extism.dll, needs it too.
    Copy-Item (Join-Path $runtime.FullName 'vcruntime140.dll') "$stage\core"

    python "$root\scripts\check-licenses.py" --output "$stage\THIRD-PARTY.md" | Out-Null
    Assert-Success
    Get-Content "$root\scripts\packaging\native-libraries.md" -Encoding utf8 |
        Add-Content "$stage\THIRD-PARTY.md" -Encoding utf8
    Copy-Item "$root\LICENSE", "$stage\THIRD-PARTY.md" "$stage\core"

    Compress-Archive "$stage\core\*" "$dist\offscreen-core-$Version-win-x64.zip" -Force

    & "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" "/DVersion=$Version" "/DStage=$stage" "/O$dist" `
        "$root\scripts\packaging\offscreen.iss"
    Assert-Success
}
finally {
    Remove-Item $stage -Recurse -Force
}
