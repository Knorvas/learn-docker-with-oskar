@echo off
rem Startar Kursappen utan att installera den (med ett fonster som visar vad den gor).
rem Vill du ha en ikon i Start-menyn? Dubbelklicka pa installera.cmd i stallet.
chcp 65001 >nul
cd /d "%~dp0"
set PYTHONIOENCODING=utf-8
rem Samma Python som installera.cmd valde (python.txt), annars py, python eller kursens egen
set "KURSPYTHON="
if exist "%LOCALAPPDATA%\KursappenDocker\python.txt" set /p KURSPYTHON=<"%LOCALAPPDATA%\KursappenDocker\python.txt"
if defined KURSPYTHON if exist "%KURSPYTHON%" goto kor
set "KURSPYTHON=py"
py -3 -c "import sys; assert sys.version_info >= (3, 10)" >nul 2>nul && goto kor
set "KURSPYTHON=python"
python -c "import sys; assert sys.version_info >= (3, 10)" >nul 2>nul && goto kor
set "KURSPYTHON=%LOCALAPPDATA%\KursappenDocker\python\python.exe"
if exist "%KURSPYTHON%" goto kor
echo Hittar ingen Python 3.10 eller nyare. Kor installera.cmd, eller installera Python:
echo   winget install -e --id Python.Python.3.13
pause
exit /b 1
:kor
"%KURSPYTHON%" verktyg\kursappen\app.py %*
pause
