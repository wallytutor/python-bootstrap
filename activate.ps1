# ----------------------------------------------------------------------------
# deno configuration:
$env:DENO_INSTALL_ROOT = "$PSScriptRoot\bin\deno"
$env:DENO_INSTALL      = "$PSScriptRoot\bin\deno"
$env:DENO_DIR          = "$PSScriptRoot\cache\deno"

# Corporate firewall by-pass
$env:DENO_TLS_CA_STORE = 'system'

# ----------------------------------------------------------------------------
# git configuration:
$env:GIT_INSTALL = "$PSScriptRoot\bin\git"

# ----------------------------------------------------------------------------
# uv configuration:
$env:UV_INSTALL   = "$PSScriptRoot\bin\uv"
$env:UV_CACHE_DIR = "$PSScriptRoot\cache\uv"
$env:UV_PROJECT   = "$PSScriptRoot"

# Do not install Python under APPDATA
$env:UV_PYTHON_INSTALL_DIR = "$PSScriptRoot\cache\python"

# For full portability
$env:UV_TOOL_DIR     = "$env:UV_CACHE_DIR\tools"
$env:UV_TOOL_BIN_DIR = "$env:UV_CACHE_DIR\bin"

# ----------------------------------------------------------------------------
# nim configuration:
$env:NIM_INSTALL = "$PSScriptRoot\bin\nim"
$env:NIMBLE_DIR  = "$PSScriptRoot\cache\nimble"

# ----------------------------------------------------------------------------
# zig configuration:
$env:ZIG_INSTALL          = "$PSScriptRoot\bin\zig"
$env:ZIG_GLOBAL_CACHE_DIR = "$PSScriptRoot\cache\zig"

# Expose zig cc / zig c++ as C/C++ compiler when Zig is installed
if (Test-Path -LiteralPath "$env:ZIG_INSTALL\zigcc.cmd") {
    $env:CC  = "$env:ZIG_INSTALL\zigcc.cmd"
    $env:CXX = "$env:ZIG_INSTALL\zigcxx.cmd"
}

# ----------------------------------------------------------------------------
# vscode configuration:
$env:VSCODE_INSTALL    = "$PSScriptRoot\bin\vscode"
$env:VSCODE_PORTABLE   = "$PSScriptRoot\cache\vscode"
$env:VSCODE_APPDATA    = "$PSScriptRoot\cache\vscode"
$env:VSCODE_EXTENSIONS = "$PSScriptRoot\cache\vscode\extensions"
$env:VSCODE_PROFILE    = "$PSScriptRoot\.vscode-profile"

# ----------------------------------------------------------------------------
# jupyter/ipython:
$env:IPYTHONDIR       = "$PSScriptRoot\.ipython"
$env:JUPYTER_DATA_DIR = "$PSScriptRoot\.jupyter"
$env:JUPYTER_PATH     = "$PSScriptRoot\.jupyter"

# ----------------------------------------------------------------------------
# append to path:
$env:PATH = "$env:UV_INSTALL;" + $env:Path
$env:PATH = "$env:GIT_INSTALL\cmd;" + $env:Path
$env:PATH = "$env:DENO_INSTALL;" + $env:Path
$env:PATH = "$env:DENO_INSTALL\bin;" + $env:Path
$env:PATH = "$env:NIM_INSTALL\bin;" + $env:Path
$env:PATH = "$env:NIMBLE_DIR\bin;" + $env:Path
$env:PATH = "$env:ZIG_INSTALL;" + $env:Path
$env:PATH = "$env:VSCODE_INSTALL\bin;" + $env:Path

# ----------------------------------------------------------------------------
function uv-add {
    uv add --system-certs @args
}

function py {
    uv run python @args
}

function ipy {
    uv run ipython @args
}

function jlab {
    uv run jupyter lab --no-browser `
        --ServerApp.token='' --ServerApp.password='' `
        @args
}

function jlab-safe {
    uv run jupyter lab --no-browser @args
}
