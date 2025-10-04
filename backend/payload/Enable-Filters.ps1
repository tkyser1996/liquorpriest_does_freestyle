# ===================================================================
# FINAL PAYLOAD SCRIPT (V3)
# ===================================================================

# --- STEP 1: ROBUST SELF-ELEVATION ---
if (-Not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $args = "& '" + $myinvocation.mycommand.definition + "'"
    Start-Process powershell -Verb runAs -ArgumentList $args
    exit
}

# --- STEP 2: ROBUST PATH DISCOVERY (MULTI-DRIVE) ---
$ErrorActionPreference = 'Stop'
$StartTime = Get-Date
Write-Host "--- Hunt: Showdown Filter Enabler (Admin Mode) ---"
Write-Host "Script started at $StartTime"
$HuntGamePath = $null
try {
    $SteamPath = (Get-ItemProperty -Path 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam').InstallPath
    if (-not $SteamPath) { throw "Could not find main Steam installation in registry." }

    $LibraryFoldersFile = Join-Path $SteamPath "steamapps\libraryfolders.vdf"
    if (-not (Test-Path $LibraryFoldersFile)) { throw "Could not find libraryfolders.vdf" }
    
    $LibraryPaths = (Get-Content $LibraryFoldersFile | Select-String -Pattern '"path"\s+"[^"]+"' -AllMatches).Matches.Value | ForEach-Object { $_ -replace '"path"\s+"', '' -replace '"', '' }
    $LibraryPaths += $SteamPath

    foreach ($path in $LibraryPaths) {
        $potentialPath = Join-Path -Path $path -ChildPath "steamapps\common\Hunt Showdown"
        if (Test-Path $potentialPath) {
            $HuntGamePath = $potentialPath
            break
        }
    }
    if (-not $HuntGamePath) { throw "Could not find 'Hunt Showdown' in any Steam library." }
    Write-Host "Found Hunt: Showdown at: $HuntGamePath"

    $GameBinPath = Join-Path -Path $HuntGamePath -ChildPath "bin\win_x64"
    $OriginalExe = Join-Path -Path $GameBinPath -ChildPath "HuntGame.exe"
    $SymlinkExe = Join-Path -Path $GameBinPath -ChildPath "eurotrucks2.exe"
    $EacSettingsJson = Join-Path -Path $HuntGamePath -ChildPath "EasyAntiCheat\Settings.json"
    $NvidiaCachePath = Join-Path -Path $env:TEMP -ChildPath "NVCamera"
}
catch {
    Write-Host "[FATAL] Path discovery failed: $($_.Exception.Message)" -ForegroundColor Red
    Read-Host "Press Enter to exit."
    exit 1
}

# --- STEP 3: APPLY MODIFICATIONS ---
Write-Host "Backing up original EAC configuration..."
$OriginalEacSettings = Get-Content -Path $EacSettingsJson -Raw
try {
    Write-Host "Applying modifications..." -ForegroundColor Yellow
    if (Test-Path $SymlinkExe) { Remove-Item $SymlinkExe -Force -ErrorAction SilentlyContinue }
    if (Test-Path $NvidiaCachePath) {
        Write-Host "Clearing Nvidia shader cache..."
        Remove-Item -Recurse -Path $NvidiaCachePath -Force -ErrorAction SilentlyContinue
    }

    Write-Host "Creating eurotrucks2.exe hard link..."
    New-Item -ItemType HardLink -Path $SymlinkExe -Target $OriginalExe -Force

    Write-Host "Patching EAC settings..."
    $EacConfig = $OriginalEacSettings | ConvertFrom-Json
    $EacConfig.executable = "bin\win_x64\eurotrucks2.exe"
    $EacConfig | ConvertTo-Json -Depth 5 | Set-Content -Path $EacSettingsJson

    Write-Host "Modifications applied. Ready to launch." -ForegroundColor Green
}
catch {
    Write-Host "[FATAL] Failed to apply modifications: $($_.Exception.Message)" -ForegroundColor Red
    Set-Content -Path $EacSettingsJson -Value $OriginalEacSettings
    Read-Host "Press Enter to exit."
    exit 1
}

# --- STEP 4: LAUNCH GAME AND WAIT ---
try {
    Write-Host "Launching Hunt: Showdown via Steam..." -ForegroundColor Cyan
    
    # This command asks Steam to launch the game using its App ID
    Start-Process "steam://run/594650"
    
    # We now wait for the HuntGame process to appear and then for it to close
    $process = Get-Process HuntGame -ErrorAction SilentlyContinue
    while (-not $process) {
        Start-Sleep -Seconds 2
        $process = Get-Process HuntGame -ErrorAction SilentlyContinue
    }
    Write-Host "Game is running... waiting for it to close."
    $process | Wait-Process
}
catch {
    Write-Host "[FATAL] Failed to launch the game process: $($_.Exception.Message)" -ForegroundColor Red
}

# (The rest of the script is unchanged)

# --- STEP 5: CLEANUP ---
Write-Host "Game has closed. Reverting all changes..." -ForegroundColor Yellow
try {
    Set-Content -Path $EacSettingsJson -Value $OriginalEacSettings
    Write-Host "Restored EAC settings."
    if (Test-Path $SymlinkExe) {
        Remove-Item $SymlinkExe -Force
        Write-Host "Removed hard link."
    }
    Write-Host "Cleanup complete." -ForegroundColor Green
}
catch {
    Write-Host "[ERROR] An error occurred during cleanup: $($_.Exception.Message)" -ForegroundColor Red
}
Start-Sleep -Seconds 4