# Stardew Valley Mod Setup and Launcher - Windows (Steam)
# Usage:
#   powershell -ExecutionPolicy Bypass -File stardew-mods.ps1 setup
#   powershell -ExecutionPolicy Bypass -File stardew-mods.ps1 play

$ErrorActionPreference = "Stop"
$GDRIVE_FILE_ID = "1BLXVLp_l_fi-p6-0aDJ9_4pKGa9XAeDc"

function Log  { param($msg) Write-Host "[INFO]  $msg" -ForegroundColor Cyan }
function Ok   { param($msg) Write-Host "[ OK ]  $msg" -ForegroundColor Green }
function Warn { param($msg) Write-Host "[WARN]  $msg" -ForegroundColor Yellow }

function Err {
    param($msg)
    Write-Host "[ERR]  $msg" -ForegroundColor Red
    exit 1
}

function Find-Game {
    $defaultPath = 'C:\Program Files (x86)\Steam\steamapps\common\Stardew Valley'
    if (Test-Path $defaultPath) { return $defaultPath }

    $vdfPath = 'C:\Program Files (x86)\Steam\steamapps\libraryfolders.vdf'
    if (Test-Path $vdfPath) {
        $content = Get-Content $vdfPath -Raw
        $regMatches = [regex]::Matches($content, '"path"\s+"([^"]+)"')
        foreach ($m in $regMatches) {
            $altPath = Join-Path $m.Groups[1].Value 'steamapps\common\Stardew Valley'
            if (Test-Path $altPath) { return $altPath }
        }
    }

    Warn 'Could not find Stardew Valley automatically.'
    $manual = Read-Host 'Enter the full path to your Stardew Valley folder'
    if (Test-Path $manual) { return $manual }
    Err "Path not found: $manual"
}

function Install-Smapi($gameDir) {
    $temp = Join-Path $env:TEMP ('smapi_' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $temp | Out-Null
    try {
        $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/Pathoschild/SMAPI/releases/latest'
        $version = $release.tag_name -replace '^v', ''
        $asset = $release.assets | Where-Object { $_.name -ceq "SMAPI-$version-installer.zip" } | Select-Object -First 1
        if (-not $asset) { throw 'Could not find the official SMAPI installer ZIP.' }
        $zip = Join-Path $temp 'smapi.zip'
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -UseBasicParsing
        Expand-Archive -LiteralPath $zip -DestinationPath $temp
        $installer = Join-Path $temp "SMAPI $version installer\internal\windows\SMAPI.Installer.exe"
        & $installer --install --no-prompt --game-path $gameDir
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $gameDir 'StardewModdingAPI.exe') -PathType Leaf) -or
            -not (Test-Path -LiteralPath (Join-Path $gameDir 'StardewModdingAPI.deps.json') -PathType Leaf)) {
            throw 'SMAPI installation did not finish.'
        }
        Ok 'SMAPI installed'
    }
    finally {
        Remove-Item -LiteralPath $temp -Recurse -Force
    }
}

function Install-ModPack($archive, $modsDir) {
    $stage = $modsDir + '.smm-setup'
    $backup = $null
    if (Test-Path -LiteralPath $modsDir) {
        $current = Get-Item -LiteralPath $modsDir -Force
        if (-not $current.PSIsContainer -or ($current.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Mods must be a regular directory.'
        }
    }
    New-Item -ItemType Directory -Path $stage | Out-Null
    try {
        $new = Join-Path $stage 'new'
        $extracted = Join-Path $stage 'extracted'
        New-Item -ItemType Directory -Path $new | Out-Null
        Expand-Archive -LiteralPath $archive -DestinationPath $extracted
        $entries = @(Get-ChildItem -LiteralPath $extracted -Force -Recurse)
        if ($entries | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }) {
            throw 'Mod archive contains a link.'
        }
        if (Test-Path -LiteralPath $modsDir) {
            Get-ChildItem -LiteralPath $modsDir -Force | Where-Object {
                -not $_.PSIsContainer -or $_.Name -in 'ConsoleCommands', 'SaveBackup'
            } | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $new -Recurse -Force }
        }

        $count = 0
        foreach ($manifest in $entries | Where-Object { -not $_.PSIsContainer -and $_.Name -eq 'manifest.json' }) {
            $folder = $manifest.Directory
            $dest = Join-Path $new $folder.Name
            if (Test-Path -LiteralPath $dest) {
                if ($folder.Name -in 'ConsoleCommands', 'SaveBackup') { continue }
                throw "Duplicate mod folder: $($folder.Name)"
            }
            # Windows PowerShell 5.1's JSON reader rejects comments used in SMAPI manifests.
            # Match quoted strings as whole tokens to preserve URLs, escapes and punctuation.
            $json = Get-Content -LiteralPath $manifest.FullName -Raw -Encoding UTF8
            $keepStrings = { param($match) if ($match.Value.StartsWith('"')) { return $match.Value }; return ' ' }
            $json = [regex]::Replace($json, '"(?:\\.|[^"\\])*"|//[^\r\n]*|/\*[\s\S]*?\*/', $keepStrings)
            $json = [regex]::Replace($json, '"(?:\\.|[^"\\])*"|,(?=\s*[\]}])', $keepStrings)
            $metadata = ConvertFrom-Json -InputObject $json
            if ($metadata.UniqueID -isnot [string] -or [string]::IsNullOrWhiteSpace($metadata.UniqueID)) {
                throw "Missing or invalid UniqueID in $($manifest.FullName)"
            }
            Copy-Item -LiteralPath $folder.FullName -Destination $dest -Recurse -Force
            $count++
        }
        if ($count -eq 0) { throw 'The archive contains no installable mods.' }

        if (Test-Path -LiteralPath $modsDir) {
            $backup = $modsDir + '_backup_' + (Get-Date -Format yyyyMMdd_HHmmss) + '_' + [guid]::NewGuid()
            [IO.Directory]::Move($modsDir, $backup)
        }
        [IO.Directory]::Move($new, $modsDir)
        if ($backup) { Ok "Previous mods backed up to $backup" }
    }
    finally {
        if ($backup -and [IO.Directory]::Exists($backup) -and -not [IO.Directory]::Exists($modsDir)) {
            [IO.Directory]::Move($backup, $modsDir)
        }
        Remove-Item -LiteralPath $stage -Recurse -Force
    }
}

function Cmd-Setup {
    Write-Host ''
    Write-Host 'Stardew Valley Mod Setup - Windows' -ForegroundColor Cyan
    Write-Host '=========================================='

    Log 'Looking for Stardew Valley...'
    $gameDir = (Get-Item -LiteralPath (Find-Game)).FullName
    $modsDir = Join-Path $gameDir 'Mods'
    Ok "Found at: $gameDir"

    Log 'Checking for SMAPI...'
    $smapiExe = Join-Path $gameDir 'StardewModdingAPI.exe'

    if (-not (Test-Path -LiteralPath (Join-Path $gameDir 'Stardew Valley.dll') -PathType Leaf) -or
        -not (Test-Path -LiteralPath (Join-Path $gameDir 'Stardew Valley.deps.json') -PathType Leaf)) {
        throw 'Select the Stardew Valley game folder containing Stardew Valley.dll.'
    }
    if ((Test-Path -LiteralPath $smapiExe -PathType Leaf) -and
        (Test-Path -LiteralPath (Join-Path $gameDir 'StardewModdingAPI.deps.json') -PathType Leaf)) {
        Ok 'SMAPI is already installed'
    } else {
        Install-Smapi $gameDir
    }

    $gdownCmd = Get-Command gdown -ErrorAction SilentlyContinue
    if (-not $gdownCmd) {
        Log 'Installing gdown...'
        $ErrorActionPreference = 'Continue'
        & pip install gdown 2>&1 | Out-Null
        $ErrorActionPreference = 'Stop'

        # Add Python Scripts to PATH for this session
        $pyScripts = Join-Path $env:APPDATA 'Python\Python314\Scripts'
        if (Test-Path $pyScripts) {
            $env:PATH = $pyScripts + ';' + $env:PATH
        }
        # Also check common Python paths
        $pyScripts2 = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python314\Scripts'
        if (Test-Path $pyScripts2) {
            $env:PATH = $pyScripts2 + ';' + $env:PATH
        }
        # Try any Python version
        $pyDirs = Get-ChildItem -Path (Join-Path $env:APPDATA 'Python') -Directory -ErrorAction SilentlyContinue
        foreach ($d in $pyDirs) {
            $s = Join-Path $d.FullName 'Scripts'
            if (Test-Path $s) { $env:PATH = $s + ';' + $env:PATH }
        }
        $pyDirs2 = Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'Programs\Python') -Directory -ErrorAction SilentlyContinue
        foreach ($d in $pyDirs2) {
            $s = Join-Path $d.FullName 'Scripts'
            if (Test-Path $s) { $env:PATH = $s + ';' + $env:PATH }
        }

        $gdownCmd = Get-Command gdown -ErrorAction SilentlyContinue
        if (-not $gdownCmd) {
            Err 'gdown installed but not found on PATH. Close and reopen PowerShell, then run setup again.'
        }
        Ok 'gdown installed'
    }

    Log 'Downloading mod pack from Google Drive...'
    $tmpDir2 = Join-Path $env:TEMP ('stardew_mods_' + (Get-Random))
    New-Item -ItemType Directory -Path $tmpDir2 -Force | Out-Null
    $zipPath = Join-Path $tmpDir2 'mods.zip'

    try {
        & gdown "https://drive.google.com/uc?id=$GDRIVE_FILE_ID" -O $zipPath
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $zipPath -PathType Leaf)) { throw 'Mod pack download failed.' }
        Install-ModPack $zipPath $modsDir
    }
    finally {
        Remove-Item -LiteralPath $tmpDir2 -Recurse -Force
    }

    Write-Host ''
    Write-Host 'Setup complete!' -ForegroundColor Green
    Write-Host '--------------------------------------'
    Write-Host "  Game:  $gameDir" -ForegroundColor Cyan
    Write-Host "  Mods:  $modsDir" -ForegroundColor Cyan
    Write-Host ''
    Write-Host '  Installed mods:'
    Get-ChildItem -Path $modsDir -Directory | Sort-Object Name | ForEach-Object {
        Write-Host "    + $($_.Name)" -ForegroundColor Green
    }
    Write-Host ''
    Write-Host '  To play: powershell -ExecutionPolicy Bypass -File stardew-mods.ps1 play' -ForegroundColor White
    Write-Host ''

}

function Cmd-Play {
    $gameDir = Find-Game
    $modsDir = Join-Path $gameDir 'Mods'

    Write-Host ''
    Write-Host '  Stardew Valley Launcher' -ForegroundColor White
    Write-Host '  -----------------------'
    Write-Host '  1 - Vanilla, no mods'
    Write-Host '  2 - Modded, SMAPI + mods'
    Write-Host ''
    $choice = Read-Host '  Choose [1/2]'

    if ($choice -eq '2') {
        $smapiExe = Join-Path $gameDir 'StardewModdingAPI.exe'
        if (Test-Path $smapiExe) {
            Write-Host 'Launching with SMAPI...'
            Start-Process -FilePath $smapiExe -WorkingDirectory $gameDir
        }
        else {
            Err 'SMAPI not found. Run setup first.'
        }
    }
    else {
        Write-Host 'Launching vanilla Stardew Valley...'
        $vanillaExe = Join-Path $gameDir 'Stardew Valley.exe'
        if (Test-Path $vanillaExe) {
            Start-Process -FilePath $vanillaExe -WorkingDirectory $gameDir
        } else {
            Write-Host 'Vanilla executable not found — launching through Steam...'
            Start-Process 'steam://rungameid/413150'
        }
    }
}

$command = ''
if ($args.Count -gt 0) { $command = $args[0] }

if ($command -eq 'setup') { Cmd-Setup }
elseif ($command -eq 'play') { Cmd-Play }
else {
    Write-Host ''
    Write-Host 'Stardew Valley Mod Manager' -ForegroundColor White
    Write-Host ''
    Write-Host '  Usage:'
    Write-Host '    powershell -ExecutionPolicy Bypass -File stardew-mods.ps1 setup   Install SMAPI + mods'
    Write-Host '    powershell -ExecutionPolicy Bypass -File stardew-mods.ps1 play    Launch vanilla or modded'
    Write-Host ''
}
