# Python Bootstrap

Initialize a portable, self-contained development environment for Python on Windows (x64, PowerShell 5.0+) using `uv` and portable `MinGit`, with optional support for **Deno**, **Nim**, **Zig**, and **Visual Studio Code**.

All binaries, caches, Python runtimes, and isolated profile/AppData directories stay inside this folder via `activate.ps1`.

## Usage

Basic installation (installs `uv` and `MinGit`, syncs the Python environment, and registers `activate.ps1` in `$PROFILE`):

```powershell
.\bootstrap.ps1
```

Install optional portable tools:

```powershell
.\bootstrap.ps1 -WithDeno -WithNim -WithZig -WithVsCode
```

Skip modifying your PowerShell `$PROFILE` with `-NoProfile`:

```powershell
.\bootstrap.ps1 -WithNim -NoProfile
```

Override default versions if needed:

```powershell
.\bootstrap.ps1 -UvVersion 0.13.7 -WithDeno -DenoVersion 2.9.8
```

When `-NoProfile` is used, activate the environment manually in each PowerShell session:

```powershell
. .\activate.ps1
```

## Parameters

| Parameter | Type | Default | Description |
| --- | --- | --- | --- |
| `-WithDeno` | switch | `false` | Download and install a portable copy of Deno. |
| `-WithNim` | switch | `false` | Download and install a portable copy of Nim (and Nimble) plus `nimlangserver`. Automatically enables `-WithZig`. |
| `-WithZig` | switch | `false` | Download and install a portable copy of Zig (with `zigcc.cmd` / `zigcxx.cmd` wrappers). |
| `-WithVsCode` | switch | `false` | Download and install a portable copy of Visual Studio Code and link its `User` settings to `.vscode-profile`. |
| `-NoProfile` | switch | `false` | Skip adding `activate.ps1` to the current user's PowerShell `$PROFILE`. |
| `-UvVersion` | string | `0.13.7` | Version of `uv` to install. |
| `-GitVersion` | string | `2.56.1.2` | Version of `MinGit` to install. |
| `-DenoVersion` | string | `2.9.8` | Version of `Deno` when `-WithDeno` is specified. |
| `-NimVersion` | string | `2.4.4` | Version of `Nim` when `-WithNim` is specified. |
| `-ZigVersion` | string | `0.17.1` | Version of `Zig` when `-WithZig` or `-WithNim` is specified. |
| `-VsCodeVersion` | string | `1.151.1` | Version of `VS Code` when `-WithVsCode` is specified. |
| `-RepoUrl` | string | `https://github.com/wallytutor/python-bootstrap.git` | Repository URL used to initialize `.git` if missing. |

## What `bootstrap.ps1` Does

1. **Activates portable paths** by sourcing `activate.ps1` (isolating `USERPROFILE`, `HOME`, `APPDATA`, `LOCALAPPDATA`, `TEMP`, and `XDG_*` under `cache\home`).
2. **Installs `uv` and `MinGit`** into `bin\uv` and `bin\git`.
3. **Initializes `.git`** from `-RepoUrl` (using Windows `schannel` TLS) if the directory was downloaded without Git metadata, restoring any missing tracked files without overwriting local files.
4. **Installs selected optional tools** into `bin\`:
   - **Deno** (`bin\deno`, cache in `cache\deno`, using the system TLS CA store).
   - **Nim** (`bin\nim`, Nimble in `cache\nimble`), which automatically enables `-WithZig` so `zig cc` / `zig c++` can serve as its compiler, and installs `nimlangserver` globally via Nimble during post-install.
   - **Zig** (`bin\zig`, cache in `cache\zig`), creating `zigcc.cmd` / `zigcxx.cmd` and setting `CC` / `CXX`. When both Nim and Zig are present, `bin\nim\config\nim.cfg` is automatically configured to use `zig cc` / `zig c++` as its Clang backend.
   - **VS Code** (`bin\vscode`, portable data in `cache\vscode`), linking `cache\vscode\user-data\User` to `.vscode-profile` via a directory junction.
5. **Syncs the Python environment** with `uv sync --system-certs`.
6. **Registers `activate.ps1`** in your PowerShell `$PROFILE` unless `-NoProfile` is set.

## Offline / Firewall Fallback

If a download or archive extraction fails (for example, behind a corporate firewall), `bootstrap.ps1` prints a summary listing each failed package's download URL and exact destination path under `cache\home\AppData\Local\Temp` (`$env:TEMP`). Download the archives in your browser to those paths and re-run `.\bootstrap.ps1` with the same flags.

## Common Commands After Activation

`activate.ps1` exposes helper functions and configures `PATH` for all installed tools:

- `uv-add <package>` — add a package using system certificates (`uv add --system-certs <package>`)
- `uv sync --system-certs` — sync the Python environment
- `py [args]` — run Python inside the project environment (`uv run python`)
- `ipy [args]` — launch IPython (`uv run ipython`)
- `jlab [args]` — launch JupyterLab without browser, token, or password
- `jlab-safe [args]` — launch JupyterLab without browser (token authentication enabled)

