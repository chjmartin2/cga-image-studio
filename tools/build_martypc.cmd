@echo off
setlocal
for %%I in ("%~dp0..") do set "MARTY_WORKSPACE=%%~fI"
set "MARTY_SOURCE=%MARTY_WORKSPACE%\external\martypc"
set "MARTY_TOOLS=%MARTY_WORKSPACE%\external\marty-toolchain"
set "CARGO_HOME=%MARTY_TOOLS%\cargo"
set "RUSTUP_HOME=%MARTY_TOOLS%\rustup"
set "LIBCLANG_PATH=%MARTY_TOOLS%\clang\clang\native"
set "MARTY_VSWHERE_DIR=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer"
set "PATH=%CARGO_HOME%\bin;%MARTY_VSWHERE_DIR%;%PATH%"
if not exist "%MARTY_WORKSPACE%\.venv\Scripts\python.exe" (
    echo The project Python environment is missing.
    exit /b 1
)
if not exist "%CARGO_HOME%\bin\cargo.exe" (
    echo The isolated Rust toolchain is missing. See docs\MARTYPC_BUILD.md.
    exit /b 1
)
if not exist "%LIBCLANG_PATH%\libclang.dll" (
    echo The isolated libclang library is missing. See docs\MARTYPC_BUILD.md.
    exit /b 1
)
if not exist "%MARTY_SOURCE%\Cargo.lock" (
    echo The MartyPC checkout is missing. See docs\MARTYPC_BUILD.md.
    exit /b 1
)
for /f "usebackq delims=" %%I in (`"%MARTY_VSWHERE_DIR%\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "MARTY_VS=%%I"
if not defined MARTY_VS (
    echo MSVC C++ build tools were not found. See docs\MARTYPC_BUILD.md.
    exit /b 1
)
call "%MARTY_VS%\Common7\Tools\VsDevCmd.bat" -no_logo -arch=x64 -host_arch=x64
if errorlevel 1 exit /b 1
pushd "%MARTY_SOURCE%"
if errorlevel 1 exit /b 1
if not exist ".git" (
    echo The active MartyPC checkout has no Git metadata.
    popd
    exit /b 1
)
set "MARTY_HEAD="
for /f "delims=" %%I in ('git rev-parse --verify HEAD') do set "MARTY_HEAD=%%I"
if not defined MARTY_HEAD (
    echo Cannot determine the active MartyPC commit.
    popd
    exit /b 1
)
rem built 0.8 supports these process-local overrides when libgit2 cannot read HEAD.
set "BUILT_OVERRIDE_martypc_eframe_GIT_COMMIT_HASH=%MARTY_HEAD%"
set "BUILT_OVERRIDE_martypc_eframe_GIT_COMMIT_HASH_SHORT=%MARTY_HEAD:~0,8%"
set "BUILT_OVERRIDE_martypc_eframe_GIT_DIRTY=false"
git diff --quiet HEAD --
if errorlevel 1 set "BUILT_OVERRIDE_martypc_eframe_GIT_DIRTY=true"
set "BUILT_OVERRIDE_martypc_eframe_GIT_HEAD_REF="
for /f "delims=" %%I in ('git symbolic-ref --quiet HEAD') do set "BUILT_OVERRIDE_martypc_eframe_GIT_HEAD_REF=%%I"
cargo build --locked --release -p martypc_eframe --bin martypc --features devtools
set "MARTY_EXIT=%ERRORLEVEL%"
if "%MARTY_EXIT%"=="0" if exist "%MARTY_SOURCE%\.git" git log -1 --format="Built commit: %%H (%%ci)"
popd
if not "%MARTY_EXIT%"=="0" exit /b %MARTY_EXIT%
"%MARTY_WORKSPACE%\.venv\Scripts\python.exe" "%MARTY_WORKSPACE%\tools\marty_build_provenance.py" record desktop
if errorlevel 1 exit /b 1
exit /b %MARTY_EXIT%
