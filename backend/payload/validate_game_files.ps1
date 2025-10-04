# -----------------------------------------------------------------------------
# Steam Game File Validator
#
# Description:
# This PowerShell script automates the process of validating the integrity of
# game files using SteamCMD. It checks for SteamCMD's existence, downloads it
# if necessary, and then runs the validation process for a specified game.
#
# Author: Gemini
# Version: 1.0
# -----------------------------------------------------------------------------

# --- Configuration ---
$steamCmdPath = "C:\SteamCMD"
$steamCmdExe = Join-Path $steamCmdPath "steamcmd.exe"
$steamCmdZip = Join-Path $steamCmdPath "steamcmd.zip"
$steamCmdUrl = "https://steamcdn-a.akamaihd.net/client/installer/steamcmd.zip"

# --- Function to Check for and Install SteamCMD ---
function Ensure-SteamCMD {
    if (-not (Test-Path $steamCmdExe)) {
        Write-Host "SteamCMD not found at '$steamCmdPath'." -ForegroundColor Yellow
        Write-Host "Attempting to download and install it..."

        # Create the directory if it doesn't exist
        if (-not (Test-Path $steamCmdPath)) {
            New-Item -Path $steamCmdPath -ItemType Directory -Force | Out-Null
        }

        # Download SteamCMD
        try {
            Write-Host "Downloading SteamCMD from '$steamCmdUrl'..."
            Invoke-WebRequest -Uri $steamCmdUrl -OutFile $steamCmdZip -UseBasicParsing
            Write-Host "Download complete." -ForegroundColor Green
        }
        catch {
            Write-Host "Error downloading SteamCMD. Please check your internet connection or the URL." -ForegroundColor Red
            Write-Host $_.Exception.Message -ForegroundColor Red
            exit
        }

        # Extract SteamCMD
        try {
            Write-Host "Extracting SteamCMD..."
            Expand-Archive -Path $steamCmdZip -DestinationPath $steamCmdPath -Force
            Write-Host "Extraction complete." -ForegroundColor Green
        }
        catch {
            Write-Host "Error extracting SteamCMD. Make sure you have permissions to write to '$steamCmdPath'." -ForegroundColor Red
            Write-Host $_.Exception.Message -ForegroundColor Red
            exit
        }

        # Clean up the zip file
        Remove-Item $steamCmdZip
    }
    else {
        Write-Host "SteamCMD found at '$steamCmdExe'." -ForegroundColor Green
    }
}

# --- Main Script Logic ---

# 1. Ensure SteamCMD is available
Ensure-SteamCMD

# 2. Get user input
Write-Host "`nPlease provide the following information:" -ForegroundColor Cyan
$steamUser = Read-Host "Enter your Steam Username"
$steamPass = Read-Host "Enter your Steam Password" -AsSecureString
$appId = Read-Host "Enter the App ID of the game to validate"
$installDir = Read-Host "Enter the full path to the game's installation directory (e.g., C:\Games\MyGame)"

# Convert the secure password to a plain text string for the command line
$bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($steamPass)
$plainPass = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
[System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)

# Validate inputs
if ([string]::IsNullOrWhiteSpace($steamUser) -or [string]::IsNullOrWhiteSpace($plainPass) -or [string]::IsNullOrWhiteSpace($appId) -or ([string]::IsNullOrWhiteSpace($installDir) -or -not (Test-Path $installDir))) {
    Write-Host "One or more inputs are invalid. The installation directory must exist. Please run the script again." -ForegroundColor Red
    exit
}

# 3. Construct and run the SteamCMD command
Write-Host "`nStarting game file validation... This may take a while." -ForegroundColor Green
Write-Host "A SteamCMD window will open. You may be prompted for a Steam Guard code there." -ForegroundColor Yellow

$arguments = "+force_install_dir `"$installDir`" +login `"$steamUser`" `"$plainPass`" +app_update $appId validate +quit"

try {
    $process = Start-Process -FilePath $steamCmdExe -ArgumentList $arguments -Wait -PassThru
    if ($process.ExitCode -eq 0) {
        Write-Host "`nValidation process completed successfully." -ForegroundColor Green
    } else {
        Write-Host "`nValidation process finished with exit code: $($process.ExitCode). Check the SteamCMD window for errors." -ForegroundColor Yellow
    }
}
catch {
    Write-Host "An error occurred while trying to run SteamCMD." -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
}

Write-Host "Script finished."
