<#
.SYNOPSIS
    Portable uv + Git (and optional Deno / Nim / Zig / VS Code).

.DESCRIPTION
    Bootstraps a self-contained Python development environment using uv
    and portable MinGit, configured via activate.ps1 so that binaries,
    caches, and runtimes stay inside this directory (PowerShell 5.x+).

.PARAMETER WithDeno
    Also download and install a portable copy of Deno.

.PARAMETER WithNim
    Also download and install a portable copy of Nim (and Nimble).
    Automatically enables -WithZig (used as Nim's C/C++ compiler).

.PARAMETER WithZig
    Also download and install a portable copy of Zig (and zig cc).

.PARAMETER WithVsCode
    Also download and install a portable copy of Visual Studio Code.

.PARAMETER NoProfile
    Skip adding activate.ps1 to the current user's PowerShell $PROFILE.

.PARAMETER UvVersion
    Version of uv to install (default: 0.13.7).

.PARAMETER GitVersion
    Version of MinGit to install (default: 2.56.1.2).

.PARAMETER DenoVersion
    Version of Deno when -WithDeno is specified (default: 2.9.8).

.PARAMETER NimVersion
    Version of Nim when -WithNim is specified (default: 2.4.4).

.PARAMETER ZigVersion
    Version of Zig when -WithZig or -WithNim is specified (default: 0.17.1).

.PARAMETER VsCodeVersion
    Version of VS Code when -WithVsCode is set (default: 1.151.1).

.PARAMETER RepoUrl
    GitHub repository URL used to initialize .git when missing.

.EXAMPLE
    .\bootstrap.ps1
    Installs uv, syncs the env, and registers activate.ps1 in $PROFILE.

.EXAMPLE
    .\bootstrap.ps1 -WithNim -NoProfile
    Installs uv, Nim, and Zig (implied) without modifying $PROFILE.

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
    [switch]$WithNim,
    [switch]$WithZig,
    [switch]$WithVsCode,
    [switch]$NoProfile,
    [string]$UvVersion     = '0.13.7',
    [string]$GitVersion    = '2.56.1.2',
    [string]$DenoVersion   = '2.9.8',
    [string]$NimVersion    = '2.4.4',
    [string]$ZigVersion    = '0.17.1',
    [string]$VsCodeVersion = '1.151.1',
    [string]$RepoUrl       = (
        'https://github.com/wallytutor/python-bootstrap.git'
    )
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:ManualDownloads = @()

# ----------------------------------------------------------------------------
# Helper functions
# ----------------------------------------------------------------------------

function Register-ManualDownload {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [string]$Url,

        [Parameter(Mandatory = $true)]
        [string]$ZipPath,

        [Parameter(Mandatory = $true)]
        [string]$TargetDir,

        [string]$RootFolder,

        [Parameter(Mandatory = $true)]
        [string]$Reason
    )

    $script:ManualDownloads += [pscustomobject]@{
        Name       = $Name
        Url        = $Url
        ZipPath    = $ZipPath
        TargetDir  = $TargetDir
        RootFolder = $RootFolder
        Reason     = $Reason
    }

    Write-Host "Failed to obtain ${Name}: $Reason" -ForegroundColor Red
    Write-Host "  Download URL : $Url" -ForegroundColor Yellow
    Write-Host "  Save file to : $ZipPath" -ForegroundColor Yellow
}

function Write-ManualDownloadSummary {
    [CmdletBinding()]
    param ()

    $sep = '-' * 76
    Write-Host ''
    Write-Host $sep -ForegroundColor Yellow
    Write-Host 'Manual download required for blocked/failed packages:' `
        -ForegroundColor Yellow
    Write-Host $sep -ForegroundColor Yellow

    foreach ($item in $script:ManualDownloads) {
        Write-Host ''
        Write-Host "[$($item.Name)]" -ForegroundColor Cyan
        Write-Host "  URL       : $($item.Url)" -ForegroundColor White
        Write-Host "  Save to   : $($item.ZipPath)" -ForegroundColor White
        Write-Host "  Target    : $($item.TargetDir)" -ForegroundColor Gray
        if (-not [string]::IsNullOrWhiteSpace($item.RootFolder)) {
            Write-Host "  Zip root  : $($item.RootFolder)" `
                -ForegroundColor Gray
        }
    }

    Write-Host ''
    Write-Host 'How to complete setup manually:' -ForegroundColor Yellow
    Write-Host '  1. Download each URL above in your browser.' `
        -ForegroundColor White
    Write-Host '  2. Save each zip to the exact "Save to" path.' `
        -ForegroundColor White
    Write-Host '  3. Re-run .\bootstrap.ps1 with the same flags.' `
        -ForegroundColor White
    Write-Host $sep -ForegroundColor Yellow
}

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

    # PS 5.1 defaults to TLS 1.0/1.1; enable TLS 1.2 while keeping any
    # newer protocols already configured on the host.
    $tls12 = [Net.SecurityProtocolType]::Tls12
    [Net.ServicePointManager]::SecurityProtocol = (
        [Net.ServicePointManager]::SecurityProtocol -bor $tls12
    )

    Write-Host "Downloading $Url..." -ForegroundColor Cyan

    # Disabling progress avoids a major Invoke-WebRequest slowdown in PS 5.1.
    $ProgressPreference = 'SilentlyContinue'
    try {
        Invoke-WebRequest -Uri $Url -OutFile $Destination -UseBasicParsing
    } catch {
        Remove-Item -LiteralPath $Destination -Force `
            -ErrorAction SilentlyContinue
        throw "Failed to download '$Url': $($_.Exception.Message)"
    }
}

function Expand-ZipArchive {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ZipPath,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DestinationPath
    )

    # Use .NET ZipFile directly instead of Expand-Archive, which breaks in
    # Windows PowerShell 5.1 when PowerShell 7's Archive module is on
    # PSModulePath (3-arg ExtractToDirectory does not exist in .NET 4.x).
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory(
        $ZipPath,
        $DestinationPath
    )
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
        [string]$TargetExe,

        [string]$RootFolder
    )

    Write-Host "Portable $Name for Windows x64" -ForegroundColor Cyan

    if (Test-Path -LiteralPath $TargetExe) {
        Write-Host "$Name is already installed at $TargetExe" `
            -ForegroundColor Green
        return $true
    }

    Write-Host "$Name not found at $TargetExe; installing..." `
        -ForegroundColor Green

    $zipPath = Join-Path -Path $env:TEMP -ChildPath $ZipName

    if (-not (Test-Path -LiteralPath $zipPath)) {
        try {
            Invoke-FileDownload -Url $Url -Destination $zipPath
        } catch {
            $failParams = @{
                Name       = $Name
                Url        = $Url
                ZipPath    = $zipPath
                TargetDir  = $TargetDir
                RootFolder = $RootFolder
                Reason     = $_.Exception.Message
            }
            Register-ManualDownload @failParams
            return $false
        }
    }

    if (-not (Test-Path -LiteralPath $zipPath)) {
        $failParams = @{
            Name       = $Name
            Url        = $Url
            ZipPath    = $zipPath
            TargetDir  = $TargetDir
            RootFolder = $RootFolder
            Reason     = "Archive not found at '$zipPath'."
        }
        Register-ManualDownload @failParams
        return $false
    }

    try {
        Write-Host "Extracting $zipPath to $TargetDir..." `
            -ForegroundColor Cyan

        $parentDir = Split-Path -Path $TargetDir -Parent
        if (-not (Test-Path -LiteralPath $parentDir)) {
            New-Item -ItemType Directory -Path $parentDir -Force |
                Out-Null
        }

        $stagingDir = "$TargetDir.tmp"
        Remove-Item -LiteralPath $stagingDir -Recurse -Force `
            -ErrorAction SilentlyContinue
        try {
            Expand-ZipArchive -ZipPath $zipPath -DestinationPath $stagingDir

            if ([string]::IsNullOrWhiteSpace($RootFolder)) {
                $sourceDir = $stagingDir
            } else {
                $sourceDir = Join-Path -Path $stagingDir `
                    -ChildPath $RootFolder
                if (-not (Test-Path -LiteralPath $sourceDir)) {
                    $msg = "Root folder '$RootFolder' not found in archive."
                    throw $msg
                }
            }

            if (Test-Path -LiteralPath $TargetDir) {
                Remove-Item -LiteralPath $TargetDir -Recurse -Force
            }

            Move-Item -LiteralPath $sourceDir -Destination $TargetDir
        } finally {
            Remove-Item -LiteralPath $stagingDir -Recurse -Force `
                -ErrorAction SilentlyContinue
        }
    } catch {
        Remove-Item -LiteralPath $zipPath -Force `
            -ErrorAction SilentlyContinue
        $reason = "Extraction failed (corrupt or blocked archive): " +
            $_.Exception.Message
        $failParams = @{
            Name       = $Name
            Url        = $Url
            ZipPath    = $zipPath
            TargetDir  = $TargetDir
            RootFolder = $RootFolder
            Reason     = $reason
        }
        Register-ManualDownload @failParams
        return $false
    }

    if (-not (Test-Path -LiteralPath $TargetExe)) {
        $msg = "Expected executable '$TargetExe' was not found."
        throw $msg
    }

    Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue
    return $true
}

function Install-Uv {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version
    )

    if ([string]::IsNullOrWhiteSpace($env:UV_INSTALL)) {
        throw 'UV_INSTALL is not set. Check activate.ps1.'
    }

    $baseUrl = 'https://releases.astral.sh/github/uv/releases/download'
    $zipName = 'uv-x86_64-pc-windows-msvc.zip'
    $exePath = Join-Path -Path $env:UV_INSTALL -ChildPath 'uv.exe'
    $params = @{
        Name      = 'uv'
        Url       = "$baseUrl/$Version/$zipName"
        ZipName   = $zipName
        TargetDir = $env:UV_INSTALL
        TargetExe = $exePath
    }

    [void](Install-FromZip @params)
}

function Install-Git {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version
    )

    if ([string]::IsNullOrWhiteSpace($env:GIT_INSTALL)) {
        throw 'GIT_INSTALL is not set. Check activate.ps1.'
    }

    $parts = $Version -split '\.'
    if ($parts.Count -eq 4) {
        $base = "$($parts[0]).$($parts[1]).$($parts[2])"
        $tag  = "v$base.windows.$($parts[3])"
    } else {
        $tag = "v$Version.windows.1"
    }

    $baseUrl = 'https://github.com/git-for-windows/git/releases/download'
    $zipName = "MinGit-$Version-64-bit.zip"
    $exePath = Join-Path -Path $env:GIT_INSTALL -ChildPath 'cmd\git.exe'
    $params = @{
        Name      = 'git'
        Url       = "$baseUrl/$tag/$zipName"
        ZipName   = $zipName
        TargetDir = $env:GIT_INSTALL
        TargetExe = $exePath
    }

    [void](Install-FromZip @params)
}

function Initialize-GitRepository {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Url
    )

    $gitDir = Join-Path -Path $PSScriptRoot -ChildPath '.git'
    if (Test-Path -LiteralPath $gitDir) {
        return
    }

    $gitExe = Join-Path -Path $env:GIT_INSTALL -ChildPath 'cmd\git.exe'
    if (-not (Test-Path -LiteralPath $gitExe)) {
        return
    }

    Write-Host "No .git found; initializing repo from $Url..." `
        -ForegroundColor Cyan

    $tmpDir = Join-Path -Path $PSScriptRoot -ChildPath '.git-clone.tmp'
    Remove-Item -LiteralPath $tmpDir -Recurse -Force `
        -ErrorAction SilentlyContinue

    try {
        & $gitExe -c http.sslBackend=schannel clone `
            --no-checkout $Url $tmpDir
        if ($LASTEXITCODE -ne 0) {
            throw "git clone failed with exit code $LASTEXITCODE."
        }

        $clonedGit = Join-Path -Path $tmpDir -ChildPath '.git'
        Move-Item -LiteralPath $clonedGit -Destination $gitDir

        & $gitExe -C $PSScriptRoot reset --mixed HEAD | Out-Null

        $tracked = & $gitExe -C $PSScriptRoot ls-files
        foreach ($relPath in $tracked) {
            $fullPath = Join-Path -Path $PSScriptRoot -ChildPath $relPath
            if (-not (Test-Path -LiteralPath $fullPath)) {
                & $gitExe -C $PSScriptRoot checkout HEAD -- $relPath
            }
        }

        Write-Host "Initialized Git repository at $PSScriptRoot" `
            -ForegroundColor Green
    } catch {
        Write-Host "Could not initialize .git: $($_.Exception.Message)" `
            -ForegroundColor Yellow
        Write-Host "  Repo URL: $Url" -ForegroundColor Yellow
    } finally {
        Remove-Item -LiteralPath $tmpDir -Recurse -Force `
            -ErrorAction SilentlyContinue
    }
}

function Install-Nim {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version
    )

    if ([string]::IsNullOrWhiteSpace($env:NIM_INSTALL)) {
        throw 'NIM_INSTALL is not set. Check activate.ps1.'
    }

    if ([string]::IsNullOrWhiteSpace($env:NIMBLE_DIR)) {
        throw 'NIMBLE_DIR is not set. Check activate.ps1.'
    }

    $zipName = "nim-${Version}_x64.zip"
    $exePath = Join-Path -Path $env:NIM_INSTALL -ChildPath 'bin\nim.exe'
    $params = @{
        Name       = 'nim'
        Url        = "https://nim-lang.org/download/$zipName"
        ZipName    = $zipName
        TargetDir  = $env:NIM_INSTALL
        TargetExe  = $exePath
        RootFolder = "nim-$Version"
    }

    [void](Install-FromZip @params)
}

function Install-Zig {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version
    )

    if ([string]::IsNullOrWhiteSpace($env:ZIG_INSTALL)) {
        throw 'ZIG_INSTALL is not set. Check activate.ps1.'
    }

    if ([string]::IsNullOrWhiteSpace($env:ZIG_GLOBAL_CACHE_DIR)) {
        throw 'ZIG_GLOBAL_CACHE_DIR is not set. Check activate.ps1.'
    }

    $rootFolder = "zig-x86_64-windows-$Version"
    $zipName    = "$rootFolder.zip"
    $exePath    = Join-Path -Path $env:ZIG_INSTALL -ChildPath 'zig.exe'
    $params = @{
        Name       = 'zig'
        Url        = "https://ziglang.org/download/$Version/$zipName"
        ZipName    = $zipName
        TargetDir  = $env:ZIG_INSTALL
        TargetExe  = $exePath
        RootFolder = $rootFolder
    }

    $installed = Install-FromZip @params
    if (-not $installed) {
        return
    }

    $zigCc  = Join-Path -Path $env:ZIG_INSTALL -ChildPath 'zigcc.cmd'
    $zigCxx = Join-Path -Path $env:ZIG_INSTALL -ChildPath 'zigcxx.cmd'

    if (-not (Test-Path -LiteralPath $zigCc)) {
        Set-Content -LiteralPath $zigCc -Encoding Ascii -Value @(
            '@echo off'
            '"%~dp0zig.exe" cc %*'
        )
    }

    if (-not (Test-Path -LiteralPath $zigCxx)) {
        Set-Content -LiteralPath $zigCxx -Encoding Ascii -Value @(
            '@echo off'
            '"%~dp0zig.exe" c++ %*'
        )
    }

    $env:CC  = $zigCc
    $env:CXX = $zigCxx
}

function Set-NimZigCc {
    [CmdletBinding()]
    param ()

    $nimCfg = Join-Path -Path $env:NIM_INSTALL -ChildPath 'config\nim.cfg'
    $zigCc  = Join-Path -Path $env:ZIG_INSTALL -ChildPath 'zigcc.cmd'

    $hasNim = Test-Path -LiteralPath $nimCfg
    $hasZig = Test-Path -LiteralPath $zigCc
    if (-not $hasNim -or -not $hasZig) {
        return
    }

    $marker = '# Portable Zig CC backend (configured by bootstrap.ps1)'
    if (Select-String -LiteralPath $nimCfg -SimpleMatch $marker -Quiet) {
        Write-Host "Nim already configured to use zig cc in $nimCfg" `
            -ForegroundColor Green
        return
    }

    Add-Content -LiteralPath $nimCfg -Encoding Ascii -Value @(
        ''
        $marker
        '@if windows:'
        '  cc = clang'
        '  clang.exe = "zigcc.cmd"'
        '  clang.linkerexe = "zigcc.cmd"'
        '  clang.cpp.exe = "zigcxx.cmd"'
        '  clang.cpp.linkerexe = "zigcxx.cmd"'
        '@end'
    )

    Write-Host "Configured Nim to use zig cc in $nimCfg" `
        -ForegroundColor Green
}

function Install-Deno {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version
    )

    if ([string]::IsNullOrWhiteSpace($env:DENO_INSTALL)) {
        throw 'DENO_INSTALL is not set. Check activate.ps1.'
    }

    $baseUrl = 'https://github.com/denoland/deno/releases/download'
    $zipName = 'deno-x86_64-pc-windows-msvc.zip'
    $exePath = Join-Path -Path $env:DENO_INSTALL -ChildPath 'deno.exe'
    $params = @{
        Name      = 'deno'
        Url       = "$baseUrl/v$Version/$zipName"
        ZipName   = $zipName
        TargetDir = $env:DENO_INSTALL
        TargetExe = $exePath
    }

    [void](Install-FromZip @params)
}

function Install-VsCode {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version
    )

    if ([string]::IsNullOrWhiteSpace($env:VSCODE_INSTALL)) {
        throw 'VSCODE_INSTALL is not set. Check activate.ps1.'
    }

    if ([string]::IsNullOrWhiteSpace($env:VSCODE_PORTABLE)) {
        throw 'VSCODE_PORTABLE is not set. Check activate.ps1.'
    }

    if ([string]::IsNullOrWhiteSpace($env:VSCODE_PROFILE)) {
        throw 'VSCODE_PROFILE is not set. Check activate.ps1.'
    }

    $baseUrl = 'https://update.code.visualstudio.com'
    $zipName = "VSCode-win32-x64-$Version.zip"
    $exePath = Join-Path -Path $env:VSCODE_INSTALL -ChildPath 'Code.exe'
    $params = @{
        Name      = 'vscode'
        Url       = "$baseUrl/$Version/win32-x64-archive/stable"
        ZipName   = $zipName
        TargetDir = $env:VSCODE_INSTALL
        TargetExe = $exePath
    }

    $installed = Install-FromZip @params
    if ($installed) {
        Set-VsCodeProfile
    }
}

function Set-VsCodeProfile {
    [CmdletBinding()]
    param ()

    if (-not (Test-Path -LiteralPath $env:VSCODE_PROFILE)) {
        New-Item -ItemType Directory -Path $env:VSCODE_PROFILE -Force |
            Out-Null
    }

    $userDataDir = Join-Path -Path $env:VSCODE_PORTABLE `
        -ChildPath 'user-data'
    if (-not (Test-Path -LiteralPath $userDataDir)) {
        New-Item -ItemType Directory -Path $userDataDir -Force | Out-Null
    }

    $userDir = Join-Path -Path $userDataDir -ChildPath 'User'
    if (Test-Path -LiteralPath $userDir) {
        $item = Get-Item -LiteralPath $userDir -Force
        $isLink = ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)
        if ($isLink) {
            Write-Host "VS Code profile already linked to $env:VSCODE_PROFILE" `
                -ForegroundColor Green
        } else {
            Write-Host "VS Code User dir exists at $userDir (not linked)." `
                -ForegroundColor Yellow
        }
        return
    }

    New-Item -ItemType Junction -Path $userDir `
        -Target $env:VSCODE_PROFILE | Out-Null
    Write-Host "Linked VS Code profile $userDir -> $env:VSCODE_PROFILE" `
        -ForegroundColor Green
}

function Get-UserProfilePath {
    [CmdletBinding()]
    param ()

    $profileVar = Get-Variable -Name PROFILE -ErrorAction SilentlyContinue
    if ($null -ne $profileVar) {
        $profilePath = [string]$profileVar.Value
        if (-not [string]::IsNullOrWhiteSpace($profilePath)) {
            return $profilePath
        }
    }

    $docsDir = [Environment]::GetFolderPath('MyDocuments')
    if ([string]::IsNullOrWhiteSpace($docsDir)) {
        $realUserProfile = $env:ORIGINAL_USERPROFILE
        if ([string]::IsNullOrWhiteSpace($realUserProfile)) {
            $realUserProfile = $env:USERPROFILE
        }
        if (-not [string]::IsNullOrWhiteSpace($realUserProfile)) {
            $docsDir = Join-Path -Path $realUserProfile -ChildPath 'Documents'
        }
    }

    if ([string]::IsNullOrWhiteSpace($docsDir)) {
        return $null
    }

    if ($PSVersionTable.PSVersion.Major -ge 6) {
        $psFolder = 'PowerShell'
    } else {
        $psFolder = 'WindowsPowerShell'
    }

    $relPath = Join-Path -Path $psFolder `
        -ChildPath 'Microsoft.PowerShell_profile.ps1'
    return (Join-Path -Path $docsDir -ChildPath $relPath)
}

function Register-UserProfile {
    [CmdletBinding()]
    param ()

    if ($NoProfile) {
        Write-Host 'Skipping automatic profile registration (-NoProfile).' `
            -ForegroundColor Yellow
        return
    }

    $profilePath = Get-UserProfilePath
    if ([string]::IsNullOrWhiteSpace($profilePath)) {
        Write-Host (
            'Skipping profile registration: could not resolve $PROFILE path.'
        ) -ForegroundColor Yellow
        return
    }

    $activateScript = Join-Path -Path $PSScriptRoot -ChildPath 'activate.ps1'

    $hasProfile = Test-Path -LiteralPath $profilePath
    if ($hasProfile -and
        (Select-String -LiteralPath $profilePath `
            -SimpleMatch $activateScript -Quiet)) {
        Write-Host "Profile already configured at $profilePath" `
            -ForegroundColor Yellow
        return
    }

    if (-not $hasProfile) {
        New-Item -ItemType File -Path $profilePath -Force | Out-Null
    }

    $escapedPath = $activateScript -replace "'", "''"
    Add-Content -LiteralPath $profilePath -Value @(
        ''
        "Write-Host '> Activating user profile' -ForegroundColor Green"
        ". '$escapedPath'"
    )

    Write-Host "Registered activation script in $profilePath" `
        -ForegroundColor Green
}

function Install-NimLangServer {
    [CmdletBinding()]
    param ()

    $nlsBin = Join-Path -Path $env:NIMBLE_DIR `
        -ChildPath 'bin\nimlangserver.cmd'
    if (Test-Path -LiteralPath $nlsBin) {
        Write-Host "Nim Language Server is already installed at $nlsBin" `
            -ForegroundColor Green
        return
    }

    $nimExe    = Join-Path -Path $env:NIM_INSTALL -ChildPath 'bin\nim.exe'
    $nimbleExe = Join-Path -Path $env:NIM_INSTALL -ChildPath 'bin\nimble.exe'

    Write-Host 'Installing Nim Language Server...' -ForegroundColor Cyan
    & $nimbleExe -y --useSystemNim `
        "--nim:$nimExe" `
        "--nimbleDir:$env:NIMBLE_DIR" `
        install nimlangserver
    if ($LASTEXITCODE -ne 0) {
        throw "nimble failed to install nls with exit code $LASTEXITCODE."
    }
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

    if ($WithNim) {
        Install-NimLangServer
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

    if ($WithNim -and -not $WithZig) {
        Write-Host (
            'Enabling -WithZig (required as C/C++ compiler for Nim).'
        ) -ForegroundColor Cyan
        $WithZig = $true
    }

    Install-Uv -Version $UvVersion
    Install-Git -Version $GitVersion
    Initialize-GitRepository -Url $RepoUrl

    if ($WithDeno) {
        Install-Deno -Version $DenoVersion
    }
    if ($WithNim) {
        Install-Nim -Version $NimVersion
    }
    if ($WithZig) {
        Install-Zig -Version $ZigVersion
    }
    if ($WithNim -or $WithZig) {
        Set-NimZigCc
    }
    if ($WithVsCode) {
        Install-VsCode -Version $VsCodeVersion
    }

    if ($script:ManualDownloads.Count -gt 0) {
        Write-ManualDownloadSummary
        exit 1
    }

    Sync-PostInstall

    Write-Host 'Bootstrap completed successfully.' -ForegroundColor Green
} catch {
    Write-Host "Bootstrap failed: $($_.Exception.Message)" `
        -ForegroundColor Red
    exit 1
}
