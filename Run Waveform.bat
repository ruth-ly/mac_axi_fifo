@echo off
setlocal
pushd "%~dp0" || exit /b 1

iverilog -g2012 -s mac_tb -o mac_tb.vvp rtl\mac.sv testbench\mac_tb.sv
if errorlevel 1 goto failed
vvp mac_tb.vvp
if errorlevel 1 goto failed
if not exist mac_tb.vcd goto failed

where.exe gtkwave.exe >nul 2>&1
if errorlevel 1 (
    echo GTKWave was not found on PATH.
    goto failed
)
start "" gtkwave.exe "mac_tb.vcd" "mac_tb.gtkw"
if errorlevel 1 goto failed
popd
exit /b 0

:failed
echo Waveform launch failed. Check the messages above.
popd
pause
exit /b 1
