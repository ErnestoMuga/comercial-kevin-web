@echo off
REM ============================================================
REM Respaldo diario de Comercial Kevin (Oracle Data Pump)
REM 1) Exporta el esquema KEVIN a C:\respaldos_kevin
REM 2) Copia el archivo a una SEGUNDA ubicacion (USB / otro disco / red)
REM 3) Borra respaldos con mas de 14 dias
REM Configura las 4 lineas SET de abajo.
REM ============================================================
SET USUARIO=KEVIN
SET CLAVE=CAMBIAR
SET SERVICIO=localhost:1521/XEPDB1
SET COPIA_EXTERNA=E:\respaldos_kevin

SET CARPETA=C:\respaldos_kevin
for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmm"') do set FECHA=%%i
SET ARCHIVO=kevin_%FECHA%

expdp %USUARIO%/%CLAVE%@%SERVICIO% schemas=KEVIN directory=RESP_KEVIN dumpfile=%ARCHIVO%.dmp logfile=%ARCHIVO%.log reuse_dumpfiles=yes
IF %ERRORLEVEL% NEQ 0 (
  echo [%DATE% %TIME%] ERROR en el respaldo %ARCHIVO% >> %CARPETA%\resultado.txt
  exit /b 1
)

REM Copia fuera del servidor (si la unidad no esta conectada, se avisa en el registro)
IF EXIST %COPIA_EXTERNA%\ (
  copy /Y %CARPETA%\%ARCHIVO%.dmp %COPIA_EXTERNA%\ >nul
  echo [%DATE% %TIME%] OK %ARCHIVO% copiado a %COPIA_EXTERNA% >> %CARPETA%\resultado.txt
) ELSE (
  echo [%DATE% %TIME%] OK %ARCHIVO% pero NO se encontro %COPIA_EXTERNA% (sin copia externa) >> %CARPETA%\resultado.txt
)

REM Retencion: 14 dias
forfiles /P %CARPETA% /M kevin_*.dmp /D -14 /C "cmd /c del @path" 2>nul
forfiles /P %CARPETA% /M kevin_*.log /D -14 /C "cmd /c del @path" 2>nul
exit /b 0
