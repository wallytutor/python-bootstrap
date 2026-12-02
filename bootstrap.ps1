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
    [switch]$Force
)

# ----------------------------------------------------------------------------
$env:DENO_INSTALL = "$PSScriptRoot\bin\deno"
$env:UV_INSTALL   = "$PSScriptRoot\bin\uv"
$env:DENO_DIR     = "$PSScriptRoot\cache\deno"
$env:UV_CACHE_DIR = "$PSScriptRoot\cache\uv"

# ----------------------------------------------------------------------------
@"
[project]
name = "pythonuv"
version = "0.1.0"
description = "Add your description here"
readme = "README.md"
requires-python = ">=3.13"
dependencies = [
    "jupyterlab>=4.6.5",
    "matplotlib>=3.11.2",
    "numpy>=2.5.4",
    "pandas>=3.1.1",
    "scipy>=1.18.1",
]

[dependency-groups]
dev = [
    "thonny>=5.0.1",
]
"@ | Out-File -FilePath "$PSScriptRoot/pyproject.toml" -Encoding utf8

# ----------------------------------------------------------------------------
@"
`$env:PATH             = "`$PSScriptRoot\bin\uv;" + `$env:Path
`$env:PATH             = "`$PSScriptRoot\bin\deno;" + `$env:Path
`$env:DENO_INSTALL     = "`$PSScriptRoot\deno"
`$env:DENO_DIR         = "`$PSScriptRoot\cache\deno"
`$env:UV_CACHE_DIR     = "`$PSScriptRoot\cache\uv"
`$env:UV_PROJECT       = "`$PSScriptRoot"
`$env:IPYTHONDIR       = "`$PSScriptRoot\.ipython"
`$env:JUPYTER_DATA_DIR = "`$PSScriptRoot\.jupyter"
`$env:JUPYTER_PATH     = "`$PSScriptRoot\.jupyter"

function uv-add {
    uv add --system-certs @args
}

function py {
    uv run python @args
}

function jupyter {
    uv run jupyter lab --no-browser ``
        --ServerApp.token='' --ServerApp.password=''
}
"@ | Out-File -FilePath "$PSScriptRoot/activate.ps1" -Encoding utf8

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
            Expand-Archive -Path $zipFile -DestinationPath $targetDir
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
    & ./bin/uv/uv.exe sync --system-certs

    if (-not (Test-Path "$PSscriptRoot\.hasprofile")) {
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
Install-Uv
if ($WithDeno) { Install-Deno }
Sync-PostInstall
