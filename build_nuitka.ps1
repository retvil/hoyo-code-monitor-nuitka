# build_nuitka.ps1 - Nuitka folder-mode build for HoYo Code Monitor
#
# Replaces the PyInstaller path (pyinstaller genshin-code-monitor.spec
# --clean). Nuitka compiles src/cli.py to native C code and emits a
# "hoyo-code-monitor.dist" folder containing the exe + DLLs + data files.
# Inno Setup packages that folder into the installer.
#
# Prerequisites (installed in CI):
#   - nuitka, ordered-set, zstandard (pip install nuitka ordered-set zstandard)
#   - MSVC Build Tools (cl.exe) - pre-installed on windows-latest
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File build_nuitka.ps1

$ErrorActionPreference = "Stop"

# 1. Read the app version from pyproject.toml.
$ver = (Select-String -Path pyproject.toml -Pattern '^version\s*=\s*"(.+)"').Matches[0].Groups[1].Value
Write-Host ("Building HoYo Code Monitor {0} (Nuitka folder mode)" -f $ver)

# 2. Clean any previous build output.
Remove-Item -Recurse -Force "build" -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force "src.cli.dist" -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force "dist" -ErrorAction SilentlyContinue

# 3. Nuitka flags.
#    --standalone           : single-folder output (not --onefile; Inno wants a dir)
#    --windows-console-mode=disable : no black console window (tray app)
#    --enable-plugin=anti-bloat : strip stdlib dev/analysis modules
#    --lto=yes              : link-time optimisation (slower build, faster exe)
#    --jobs=<n>             : parallel C compile
#    --remove-output        : remove intermediate .build dir
#    --output-dir=dist      : put the .dist folder under dist/
#    --output-filename      : name the entry exe
#    --include-data-dir     : ship Playwright driver + templates + config beside
#                            the exe so ensure_chromium() and templates_dir()
#                            find them in the frozen layout
#    --include-package=playwright : bundle the Playwright Python driver
#    --nofollow-import-to   : drop dev/analysis tooling from the bundle
$jobs = [Environment]::ProcessorCount
if ($jobs -lt 2) {
    $jobs = 2
}

$nuitka_args = @(
    "--standalone",
    "--windows-console-mode=disable",
    "--enable-plugin=anti-bloat",
    "--lto=yes",
    "--jobs=$jobs",
    "--remove-output",
    "--output-dir=dist",
    "--output-filename=hoyo-code-monitor",
    # Non-interactive CI: allow Nuitka to auto-download dependency tools it
    # needs (Dependency Walker on Windows) into its local cache without
    # prompting.
    "--assume-yes-for-downloads",
    # Reuse .o files from previous CI runs when the source is unchanged.
    # Cuts follow-up builds from ~15-25 min to ~3-5 min.
    "--cache-results=yes",
    # Nuitka sets sys.frozen=True in the compiled exe, so the source-mode
    # paths.py / cookies_login.py / autostart.py frozen-detection all works
    # unchanged. The data files below land beside the exe in the .dist
    # folder; templates_dir() finds them there.
    "--include-data-dir=templates=templates",
    "--include-data-files=config.toml=config.toml",
    "--include-package=playwright",
    "--nofollow-import-to=unittest,test,pytest,doctest,pdb,pdbpp",
    "--nofollow-import-to=setuptools,pip,distutils,pkg_resources",
    "--nofollow-import-to=email.mime,http.server,xmlrpc,pydoc",
    "src/cli.py"
)

# 4. Run the build.
# Note: pass the flag array explicitly ($nuitka_args), not via "@nuitka_args"
# - that syntax is PowerShell *splatting* and only works on hashtables,
# so it would throw on an array.
Write-Host ("Nuitka args: {0}" -f ($nuitka_args -join " "))
python -m nuitka $nuitka_args

if ($LASTEXITCODE -ne 0) {
    Write-Host "Nuitka build FAILED (exit $LASTEXITCODE)" -ForegroundColor Red
    exit $LASTEXITCODE
}

# 5. Nuitka names the output folder after the entry script it was given
# ("cli.dist" for "src/cli.py"), not after --output-filename. Rename it to
# the layout the Inno script expects ("dist\hoyo-code-monitor").
$distDir = "dist\cli.dist"
$targetDir = "dist\hoyo-code-monitor"
if (Test-Path $distDir) {
    if (Test-Path $targetDir) {
        Remove-Item -Recurse -Force $targetDir
    }
    Rename-Item $distDir "hoyo-code-monitor"
}

# 6. Report the output.
if (Test-Path $targetDir) {
    $total = (Get-ChildItem $targetDir -Recurse -File | Measure-Object -Property Length -Sum).Sum / 1MB
    $count = (Get-ChildItem $targetDir -Recurse -File | Measure-Object).Count
    Write-Host ("Nuitka build OK: {0} ({1} MB, {2} files)" -f $targetDir, [math]::Round($total, 1), $count)
} else {
    Write-Host "WARNING: $targetDir not found after build" -ForegroundColor Yellow
    exit 1
}
