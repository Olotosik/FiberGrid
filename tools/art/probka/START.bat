@echo off
chcp 65001 >nul
title FiberGrid - budynki calej mapy
cd /d "%~dp0"
set "B="
for /d %%d in ("%ProgramFiles%\Blender Foundation\Blender*") do if exist "%%d\blender.exe" set "B=%%d\blender.exe"
if not defined B if exist "%ProgramFiles(x86)%\Steam\steamapps\common\Blender\blender.exe" set "B=%ProgramFiles(x86)%\Steam\steamapps\common\Blender\blender.exe"
if not defined B (
  echo Nie znalazlem Blendera w Program Files.
  echo Zainstaluj go z blender.org i uruchom ten plik jeszcze raz.
  pause
  exit /b 1
)
echo Uzywam: %B%
"%B%" -b --factory-startup -P kieruj.py 2>&1 | findstr /b ">>> Error Traceback"
if exist wynik_C_gotowe.txt (echo Gotowe. Napisz do Claude: gotowe) else (echo Cos poszlo nie tak. Wyslij zrzut tego okna.)
pause
