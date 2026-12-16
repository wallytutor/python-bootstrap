<#
.SYNOPSIS
    Portable installation of a uv (and optionally Deno) environment on Windows x64.

.DESCRIPTION
    Bootstraps a self-contained Python development environment using uv,
    configured via activate.ps1 so that binaries, caches, and Python runtimes
    stay inside this directory. Compatible with Windows PowerShell 5.x.

.PARAMETER WithDeno
    Also download and install a portable copy of Deno.

.PARAMETER NoProfile
    Skip adding activate.ps1 to the current user's PowerShell $PROFILE.

.PARAMETER UvVersion
    Version of uv to install (default: 0.13.7).

.PARAMETER DenoVersion
    Version of Deno to install when -WithDeno is specified (default: 2.9.8).

.EXAMPLE
    .\bootstrap.ps1
    Installs uv, syncs the environment, and registers activate.ps1 in $PROFILE.

.EXAMPLE
    .\bootstrap.ps1 -WithDeno -NoProfile
    Installs uv and Deno, syncs the environment, and leaves $PROFILE untouched.

.NOTES
    Author: Walter Dal'Maz Silva

    Common uv commands after activation:
      - Adding packages : uv add --system-certs <package>
      - Syncing env     : uv sync --system-certs
#>

#Requires -Version 5.0

[CmdletBinding()]
param (
    [switch]$WithDeno,
    [switch]$NoProfile,
    [string]$UvVersion   = '0.13.7',
    [string]$DenoVersion = '2.9.8'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ----------------------------------------------------------------------------
# Helper functions
# ----------------------------------------------------------------------------

function Invoke-FileDownload {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Url,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Destination
    )

    # PowerShell 5.1 defaults to TLS 1.0/1.1; enable TLS 1.2 without dropping
    # any newer protocols already configured on the host.
    [Net.ServicePointManager]::SecurityProtocol = (
        [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    )

    Write-Host "Downloading $Url..." -ForegroundColor Cyan

    # Disabling the progress bar avoids a major Invoke-WebRequest slowdown in PS 5.1.
    $ProgressPreference = 'SilentlyContinue'
    try {
        Invoke-WebRequest -Uri $Url -OutFile $Destination -UseBasicParsing
    } catch {
        Remove-Item -LiteralPath $Destination -Force -ErrorAction SilentlyContinue
        throw "Failed to download '$Url': $($_.Exception.Message)"
    }
}

function Install-FromZip {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Url,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ZipName,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$TargetDir,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$TargetExe
    )

    Write-Host "Portable $Name for Windows x64" -ForegroundColor Cyan

    if (Test-Path -LiteralPath $TargetExe) {
        Write-Host "$Name is already installed at $TargetExe" -ForegroundColor Green
        return
    }

    Write-Host "$Name not found at $TargetExe; installing..." -ForegroundColor Green

    $zipPath = Join-Path -Path $env:TEMP -ChildPath $ZipName

    if (-not (Test-Path -LiteralPath $zipPath)) {
        Invoke-FileDownload -Url $Url -Destination $zipPath
    }

    if (-not (Test-Path -LiteralPath $zipPath)) {
        throw "Download of $Name completed, but archive was not found at '$zipPath'."
    }

    try {
        Write-Host "Extracting $zipPath to $TargetDir..." -ForegroundColor Cyan
        Expand-Archive -LiteralPath $zipPath -DestinationPath $TargetDir -Force
    } catch {
        Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue
        throw "Failed to extract '$zipPath' to '$TargetDir'. Please download/extract '$Url' manually. Details: $($_.Exception.Message)"
    }

    if (-not (Test-Path -LiteralPath $TargetExe)) {
        throw "Extraction succeeded, but expected executable '$TargetExe' was not found."
    }

    Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue
}

function Install-Uv {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version
    )

    if ([string]::IsNullOrWhiteSpace($env:UV_INSTALL)) {
        throw 'Environment variable UV_INSTALL is not set. Check activate.ps1.'
    }

    $zipName = 'uv-x86_64-pc-windows-msvc.zip'
    $params = @{
        Name      = 'uv'
        Url       = "https://releases.astral.sh/github/uv/releases/download/$Version/$zipName"
        ZipName   = $zipName
        TargetDir = $env:UV_INSTALL
        TargetExe = (Join-Path -Path $env:UV_INSTALL -ChildPath 'uv.exe')
    }

    Install-FromZip @params
}

function Install-Deno {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version
    )

    if ([string]::IsNullOrWhiteSpace($env:DENO_INSTALL)) {
        throw 'Environment variable DENO_INSTALL is not set. Check activate.ps1.'
    }

    $zipName = 'deno-x86_64-pc-windows-msvc.zip'
    $params = @{
        Name      = 'deno'
        Url       = "https://github.com/denoland/deno/releases/download/v$Version/$zipName"
        ZipName   = $zipName
        TargetDir = $env:DENO_INSTALL
        TargetExe = (Join-Path -Path $env:DENO_INSTALL -ChildPath 'deno.exe')
    }

    Install-FromZip @params
}

function Register-UserProfile {
    [CmdletBinding()]
    param ()

    if ($NoProfile) {
        Write-Host 'Skipping automatic profile registration (-NoProfile).' -ForegroundColor Yellow
        return
    }

    $activateScript = Join-Path -Path $PSScriptRoot -ChildPath 'activate.ps1'

    if ((Test-Path -LiteralPath $PROFILE) -and
        (Select-String -LiteralPath $PROFILE -SimpleMatch $activateScript -Quiet)) {
        Write-Host "Profile already configured at $PROFILE" -ForegroundColor Yellow
        return
    }

    if (-not (Test-Path -LiteralPath $PROFILE)) {
        New-Item -ItemType File -Path $PROFILE -Force | Out-Null
    }

    $escapedPath = $activateScript -replace "'", "''"
    Add-Content -LiteralPath $PROFILE -Value @(
        ''
        "Write-Host '> Activating user profile' -ForegroundColor Green"
        ". '$escapedPath'"
    )

    Write-Host "Registered activation script in $PROFILE" -ForegroundColor Green
}

function Sync-PostInstall {
    [CmdletBinding()]
    param ()

    $uvExe = Join-Path -Path $env:UV_INSTALL -ChildPath 'uv.exe'

    Write-Host 'Syncing Python environment with uv...' -ForegroundColor Cyan
    & $uvExe sync --system-certs
    if ($LASTEXITCODE -ne 0) {
        throw "uv sync failed with exit code $LASTEXITCODE."
    }

    Register-UserProfile
}

# ----------------------------------------------------------------------------
# Main execution
# ----------------------------------------------------------------------------

try {
    $activatePath = Join-Path -Path $PSScriptRoot -ChildPath 'activate.ps1'
    if (-not (Test-Path -LiteralPath $activatePath)) {
        throw "Required script not found: '$activatePath'"
    }

    . $activatePath

    Install-Uv -Version $UvVersion
    if ($WithDeno) {
        Install-Deno -Version $DenoVersion
    }

    Sync-PostInstall

    Write-Host 'Bootstrap completed successfully.' -ForegroundColor Green
} catch {
    Write-Host "Bootstrap failed: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
