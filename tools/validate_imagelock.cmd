@echo off
setlocal
for %%I in ("%~dp0..") do set "VALIDATE_ROOT=%%~fI"
set "CARGO_HOME=%VALIDATE_ROOT%\external\marty-toolchain\cargo"
set "RUSTUP_HOME=%VALIDATE_ROOT%\external\marty-toolchain\rustup"
set "PATH=%CARGO_HOME%\bin;%PATH%"
if not exist "%VALIDATE_ROOT%\.venv\Scripts\python.exe" (
    echo The project Python environment is missing.
    exit /b 1
)
for /f "usebackq delims=" %%I in (`"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VALIDATE_VS=%%I"
if not defined VALIDATE_VS (
    echo Visual Studio C++ Build Tools were not found.
    exit /b 1
)
call "%VALIDATE_VS%\Common7\Tools\VsDevCmd.bat" -no_logo -arch=x64 -host_arch=x64
if errorlevel 1 exit /b 1
if not exist "%VALIDATE_ROOT%\external\research\imagelock-validation\src" mkdir "%VALIDATE_ROOT%\external\research\imagelock-validation\src"
copy /y "%VALIDATE_ROOT%\tools\validate_imagelock.rs" "%VALIDATE_ROOT%\external\research\imagelock-validation\src\main.rs" >nul
copy /y "%VALIDATE_ROOT%\tools\validate_imagelock.Cargo.toml" "%VALIDATE_ROOT%\external\research\imagelock-validation\Cargo.toml" >nul
"%VALIDATE_ROOT%\.venv\Scripts\python.exe" "%VALIDATE_ROOT%\tools\marty_build_provenance.py" prepare imagelock
if errorlevel 1 exit /b 1
cargo build --offline --release --manifest-path "%VALIDATE_ROOT%\external\research\imagelock-validation\Cargo.toml" --target-dir "%VALIDATE_ROOT%\external\research\imagelock-validation\target"
if errorlevel 1 exit /b 1
"%VALIDATE_ROOT%\.venv\Scripts\python.exe" "%VALIDATE_ROOT%\tools\marty_build_provenance.py" record imagelock
if errorlevel 1 exit /b 1
if /i "%~1"=="--build-only" exit /b 0
if "%~1"=="" exit /b 0
"%VALIDATE_ROOT%\external\research\imagelock-validation\target\release\validate_imagelock.exe" "%VALIDATE_ROOT%" %*


