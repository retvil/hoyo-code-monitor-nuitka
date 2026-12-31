# build_nuitka.ps1 — Nuitka folder-mode build for HoYo Code Monitor
#
# Replaces the PyInstaller path (`pyinstaller genshin-code-monitor.spec
# --clean`). Nuitka compiles src/cli.py to native C code and emits a
# "src.cli.dist" folder containing the exe + DLLs + data files. Inno Setup
# packages that folder into the installer.
#
# Prerequisites (installed in CI):
#   - nuitka, ordered-set, zstandard (pip install nuitka ordered-set zstandard)
#   - MSVC Build Tools (cl.exe) — pre-installed on windows-latest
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
#    --include-data-dir     : ship Playwright driver (node.exe + lib) so
#                             cookie-login works without a separate browser install
#    --nofollow-import-to   : drop dev/analysis tooling from the bundle
$jobs = [Environment]::ProcessorCount
if ($jobs -lt 2) { $jobs = 2 }

$nuitka_args = @(
    "--standalone",
    "--windows-console-mode=disable",
    "--enable-plugin=anti-bloat",
    "--lto=yes",
    ("--jobs={0}" -f $jobs),
    "--remove-output",
    "--output-dir=dist",
    "--output-filename=hoyo-code-monitor",
    # Nuitka sets sys.frozen=True in the compiled exe, so the source-mode
    # paths.py / cookies_login.py / autostart.py frozen-detection all works
    # unchanged. The data files below land beside the exe in the .dist
    # folder; templates_dir() finds them there.
    "--include-data-dir=templates=templates",
    "--include-data-files=config.toml=config.toml",
    # Playwright driver (node.exe + lib) must be inside the bundle so
    # ensure_chromium() can install Chromium without a network round-trip
    # at first re-login.
    "--include-data-dir=playwright/driver=playwright/driver",
    "--include-package=playwright",
    "--nofollow-import-to=unittest,test,pytest,doctest,pdb,pdbpp",
    "--nofollow-import-to=setuptools,pip,distutils,pkg_resources",
    "--nofollow-import-to=email.mime,http.server,xmlrpc,pydoc",
    "src/cli.py"
)

# 4. Run the build.
Write-Host ("Nuitka args: {0}" -f ($nuitka_args -join " "))
python -m nuitka $nuitka_args

if ($LASTEXITCODE -ne 0) {
    Write-Host "Nuitka build FAILED (exit $LASTEXITCODE)" -ForegroundColor Red
    exit $LASTEXITCODE
}

# 5. Report the output.
$distDir = "dist\src.cli.dist"
if (Test-Path $distDir) {
    $total = (Get-ChildItem $distDir -Recurse -File | Measure-Object -Property Length -Sum).Sum / 1MB
    $count = (Get-ChildItem $distDir -Recurse -File | Measure-Object).Count
    Write-Host ("Nuitka build OK: {0} ({1} MB, {2} files)" -f $distDir, [math]::Round($total,1), $count)
} else {
    Write-Host "WARNING: dist\src.cli.dist not found after build" -ForegroundColor Yellow
}
