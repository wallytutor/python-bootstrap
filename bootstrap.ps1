# ============================================================================
# Script .....: bootstrap.ps1
# Application : Portable installation of uv environment on Windows x64
# Author .....: Walter Dal'Maz Silva
#
# Usage
# =====
#
# - Adding packages
#     ./uv --system-certs add <package>
#
# - Syncing the environment
#     ./uv sync --system-certs
#
# ============================================================================

param (
    [switch]$WithDeno,
    [switch]$NoProfile
)

# ----------------------------------------------------------------------------

. "$PSScriptRoot\activate.ps1"

# ----------------------------------------------------------------------------
function Install-FromZip {
    param (
        [string]$name,
        [string]$urlFile,
        [string]$zipFile,
        [string]$targetDir,
        [string]$targetExe
    )
    Write-Host "Portable $name in Windows x64" -Foreground Cyan

    # Maybe in the future
    $zipFile = Join-Path $env:TEMP $zipFile

    if (!(Test-Path $targetDir)) {
        Write-Host "Application $name not found at $targetDir..." `
            -Foreground Green

        # Download if needed:
        if (!(Test-Path $zipFile)) {
            Start-BitsTransfer `
                -Source $urlFile `
                -Destination $zipFile `
                -ErrorAction Stop
        }

        # Test and extract:
        if (!(Test-Path $zipFile)) {
            Write-Host "Downloading $name failed, try again..." `
                -Foreground Red
        } else {
            try {
                Expand-Archive -Path $zipFile -DestinationPath $targetDir
            } catch {
                Write-Host "Failed to extract $zipFile to $targetDir" `
                    -Foreground Red

                Write-Host "Please download/extract $urlFile manually" `
                    -Foreground Red

                Remove-Item -Force $zipFile
                exit 1
            }
        }

        # Test and delete:
        if (!(Test-Path "$targetExe")) {
            Write-Host "Expansion of $zipFile failed, try again..." `
                -Foreground Red
        } else {
            Remove-Item -Force $zipFile
        }
    }
}

function Install-Uv {
    # Path to the version to download:
    $releases="https://releases.astral.sh/github/uv/releases/download"
    $zipFile="uv-x86_64-pc-windows-msvc.zip"
    $urlFile="$releases/0.13.7/$zipFile"
    $targetDir="$env:UV_INSTALL"

    Install-FromZip "uv" $urlFile $zipFile $targetDir "$targetDir\uv.exe"
}

function Install-Deno {
    # Path to the version to download:
    $releases="https://github.com/denoland/deno/releases/download"
    $zipFile="deno-x86_64-pc-windows-msvc.zip"
    $urlFile="$releases/v2.9.8/$zipFile"
    $targetDir="$env:DENO_INSTALL"

    Install-FromZip "deno" $urlFile $zipFile $targetDir "$targetDir\deno.exe"
}

function Sync-PostInstall {
    & (Join-Path $env:UV_INSTALL 'uv.exe') sync --system-certs

    if ($NoProfile) {
        Write-Host "Skipping profile automatic loading..." `
            -Foreground Yellow
    } elseif (Test-Path "$PSscriptRoot\.hasprofile") {
        Write-Host "Profile already configured at $PROFILE" `
            -Foreground Yellow
    } else {
        if (-not (Test-Path $PROFILE)) {
            New-Item -ItemType File -Path $PROFILE -Force | Out-Null
        }

        Add-Content -Path $PROFILE -Value @(
            'Write-Host "> Activating user profile" -ForegroundColor green'
            ". $PSScriptRoot\activate.ps1"
        )

        New-Item -ItemType File -Path "$PSscriptRoot\.hasprofile" -Force | Out-Null
    }
}

# ----------------------------------------------------------------------------

# TODO update and add a throw/catch logic here so that post-install is not
# executed on fail, so we avoid precipitated exit.
Install-Uv
if ($WithDeno) { Install-Deno }
Sync-PostInstall
