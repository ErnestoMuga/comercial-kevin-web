@echo off
REM Genera un certificado autofirmado para HTTPS (valido 2 anos) en kevin.p12
REM Cambia 192.168.1.50 por la IP FIJA del servidor y CLAVE_P12 por una clave tuya.
SET IP=192.168.1.50
SET CLAVE_P12=CAMBIAR_CLAVE
keytool -genkeypair -alias kevin -keyalg RSA -keysize 2048 -storetype PKCS12 -keystore kevin.p12 -storepass %CLAVE_P12% -validity 730 -dname "CN=Comercial Kevin, O=Comercial Kevin, C=PE" -ext "SAN=dns:localhost,ip:127.0.0.1,ip:%IP%"
keytool -exportcert -alias kevin -keystore kevin.p12 -storepass %CLAVE_P12% -rfc -file kevin.cer
echo.
echo Listo: kevin.p12 (copiar a la carpeta de la aplicacion) y kevin.cer (instalar en cada PC cliente).
pause
