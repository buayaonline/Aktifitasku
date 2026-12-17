@echo off
setlocal
cd /d "%~dp0"

set "TARGET_SCRIPT="
for /f "delims=" %%F in ('dir /b /a-d /o-n "aktifitasku-*.ps1" 2^>nul') do (
    set "TARGET_SCRIPT=%%F"
    goto :run
)

echo [ERROR] File skrip aktifitasku-*.ps1 tidak ditemukan di folder: %~dp0
pause
exit /b 1

:run
echo Menjalankan %TARGET_SCRIPT% ...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0%TARGET_SCRIPT%"
if errorlevel 1 (
    echo.
    echo [PERINGATAN] Skrip berhenti dengan kode error %errorlevel%.
    pause
)
endlocal
