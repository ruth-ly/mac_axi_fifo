@echo off
setlocal
set "target=%~1"
if not defined target set "target=flow"
call "%~dp0scripts\run.bat" "%target%" wave
if errorlevel 1 (
    echo Waveform launch failed. Check the messages above.
    pause
    exit /b 1
)
exit /b 0
