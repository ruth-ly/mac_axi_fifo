@echo off
setlocal
pushd "%~dp0.." || exit /b 1
if not exist sim mkdir sim
if not exist sim goto failed
cd sim || goto failed

set "tests=mac fifo mac_fifo_top axi_master axi_slave display_controller system_top"
set "target=%~1"
if not defined target set "target=all"
set "matched="
for %%T in (%tests%) do (
    if /i "%target%"=="all" (
        call :simulate %%T_tb
        if errorlevel 1 goto failed
    ) else if /i "%target%"=="%%T" (
        set "matched=%%T_tb"
        call :simulate %%T_tb
        if errorlevel 1 goto failed
    )
)
if /i "%target%"=="all" goto done
if not defined matched (
    echo Choose all or one of %tests%
    goto failed
)
if /i "%~2"=="wave" (
    where.exe gtkwave.exe >nul 2>&1 || goto failed
    start "" gtkwave.exe "%matched%.vcd" "..\waveforms\%matched%.gtkw"
    if errorlevel 1 goto failed
)
:done
popd
exit /b 0

:simulate
echo.
echo Running %1
iverilog -g2012 -Wall -s %1 -y ../rtl -Y .sv -o %1.vvp ../testbench/%1.sv
if errorlevel 1 exit /b 1
vvp %1.vvp
if errorlevel 1 exit /b 1
if not exist "%1.vcd" exit /b 1
exit /b 0

:failed
popd
exit /b 1
