@echo off
setlocal

set ROOT=%~dp0
set SDCC=C:\Program Files\SDCC\bin
set TOOLS=%ROOT%..\RomWBW\Tools
set PATH=%SDCC%;%TOOLS%\tasm32;%PATH%
set TASMTABS=%TOOLS%\tasm32
set INCLUDES=-I%ROOT%cvtune\include
set /a ENGINE_OFF=0x7000-0x0100

cd /d "%ROOT%"

if not exist cvtune\obj mkdir cvtune\obj

echo [1/6] TASM engine.asm ...
tasm -t80 -b -g3 -dWBW cvtune/asm/engine.asm cvtune/asm/engine.bin || exit /b 1

cd /d "%ROOT%cvtune\asm"
echo [2/6] SDAS asm stubs ...
sdasz80 -o crt0.rel crt0.asm || exit /b 1
sdasz80 -o engine_asm.rel engine_asm.asm || exit /b 1
sdasz80 -o cpm_asm.rel cpm_asm.asm || exit /b 1

cd /d "%ROOT%cvtune\src"
echo [3/6] SDCC compile C sources ...
for %%F in (*.c) do sdcc -mz80 -c --std-sdcc99 %INCLUDES% %%F || exit /b 1

echo [4/6] SDCC link ...
sdcc -mz80 --no-std-crt0 --code-loc 0x0100 --data-loc 0x4100 -o ..\obj\cvtune.ihx ^
  ..\asm\crt0.rel ..\asm\engine_asm.rel ..\asm\cpm_asm.rel classify.rel cli.rel cpm.rel engine.rel load.rel main.rel playlist.rel shared.rel ui.rel vtunecfg.rel || exit /b 1

cd /d "%ROOT%cvtune\obj"
echo [5/6] IHX to COM ...
packihx cvtune.ihx > cvtune.bin
makebin -p -o 256 cvtune.ihx cvtune.com

echo [6/6] Splice engine.bin at 0x7000 ...
powershell -NoProfile -Command ^
  "$off=%ENGINE_OFF%; $com=[IO.File]::ReadAllBytes('cvtune.com'); $eng=[IO.File]::ReadAllBytes('..\asm\engine.bin'); $need=$off+$eng.Length; if($com.Length -lt $need){ $n=New-Object byte[] $need; [Array]::Copy($com,0,$n,0,$com.Length); $com=$n }; [Array]::Copy($eng,0,$com,$off,$eng.Length); $end=$need; while($end -gt 0x200 -and $com[$end-1] -eq 0){ $end-- }; $t=New-Object byte[] $end; [Array]::Copy($com,0,$t,0,$end); [IO.File]::WriteAllBytes('cvtune.com',$t)" || exit /b 1

copy /Y cvtune.com "%ROOT%cvtune.com" || exit /b 1
if exist "%ROOT%..\RomWBW\Binary\Apps" (
  copy /Y cvtune.com "%ROOT%..\RomWBW\Binary\Apps\" || exit /b 1
)
echo Built %ROOT%cvtune.com
