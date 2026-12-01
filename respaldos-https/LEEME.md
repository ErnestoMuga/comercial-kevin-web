# Respaldos programados y HTTPS

## A. Respaldos (Oracle Data Pump)
1. Crea la carpeta `C:\respaldos_kevin` en el servidor y copia ahí `respaldo_kevin.bat`.
2. Como SYSTEM (XEPDB1) ejecuta `01_preparar_respaldos.sql` (una vez).
3. Edita `respaldo_kevin.bat`: clave de KEVIN y `COPIA_EXTERNA` (USB, otro disco o carpeta de red).
4. Pruébalo a mano (doble clic) y revisa que aparezca el `.dmp` y `resultado.txt`.
5. Ejecuta `programar_respaldo.bat` como administrador: queda programado a las 22:30 diarias.
6. **Prueba de restauración** con `restaurar_prueba.sql` al menos una vez.

Regla 3-2-1: 3 copias, 2 medios distintos, 1 fuera del local. Retención: 14 días.
El `.bat` contiene la clave de KEVIN: protege la carpeta (solo el administrador de Windows).

## B. HTTPS
1. En el servidor, ejecuta `crear_certificado.bat` (pon la IP fija del servidor y una clave).
2. Copia `kevin.p12` junto a la aplicación y `application-https.properties` a `src/main/resources/`
   (o a la carpeta del .jar). Pon la clave en `server.ssl.key-store-password`.
3. Arranca con el perfil `https`. Entra a `https://IP-DEL-SERVIDOR:8443`.
4. Para quitar la advertencia del navegador: en cada PC instala `kevin.cer`
   (doble clic > Instalar certificado > Equipo local > "Entidades de certificación raíz de confianza").
5. Abre el puerto 8443 en el Firewall de Windows del servidor (y cierra el 8080 si lo habías abierto).

Con un dominio público real, lo profesional es un proxy (Caddy/Nginx) con Let's Encrypt;
para una red local de minimarket, el certificado autofirmado instalado en las PCs es suficiente.
