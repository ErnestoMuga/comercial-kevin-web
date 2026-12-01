@echo off
cd /d "%~dp0"

where javaw >nul 2>nul
if errorlevel 1 (
  echo No se encontro Java en esta computadora.
  echo Instale el JDK 17 o superior e intente de nuevo.
  pause
  exit /b 1
)

if not exist "comercial-kevin-1.0.jar" (
  echo No se encontro el archivo comercial-kevin-1.0.jar en esta carpeta.
  echo Copielo aqui junto a este archivo. Vea la GUIA_INSTALACION.
  pause
  exit /b 1
)

start "" javaw -jar "comercial-kevin-1.0.jar"
