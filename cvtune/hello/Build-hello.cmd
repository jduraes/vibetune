@echo off
setlocal
set ROOT=%~dp0..\..
set SDCC=C:\Program Files\SDCC\bin
set PATH=%SDCC%;%PATH%

cd /d "%ROOT%\cvtune\hello"
sdcc -mz80 --code-loc 0x0100 --data-loc 0x4100 -o hello.ihx hello.c || exit /b 1
packihx hello.ihx > hello.bin
makebin -s 65536 hello.ihx hello.com
copy /Y hello.com "%ROOT%\hello.com"
echo Built %ROOT%\hello.com
