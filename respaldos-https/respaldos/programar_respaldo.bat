@echo off
REM Ejecutar COMO ADMINISTRADOR (clic derecho > Ejecutar como administrador).
REM Crea la tarea programada: respaldo todos los dias a las 22:30.
REM Ajusta la ruta si guardaste respaldo_kevin.bat en otro lugar.
schtasks /Create /TN "Respaldo Comercial Kevin" /TR "C:\respaldos_kevin\respaldo_kevin.bat" /SC DAILY /ST 22:30 /RL HIGHEST /F
echo.
echo Para probarla ahora:  schtasks /Run /TN "Respaldo Comercial Kevin"
pause
