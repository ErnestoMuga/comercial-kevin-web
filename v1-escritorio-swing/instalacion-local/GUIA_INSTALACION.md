# Comercial Kevin: guía de instalación

El sistema se instala en **una computadora servidor** (con la base de datos Oracle) y se usa desde **todas las computadoras de ventas que quieras**, conectadas a la misma red local.

```
 SERVIDOR (siempre encendido)               COMPUTADORAS DE VENTAS
 ┌──────────────────────────────┐           ┌───────────────────────────┐
 │ Oracle 21c XE                │ ◄─ red ── │ comercial-kevin-1.0.jar   │
 │ usuarios KEVIN y KEVIN_APP   │   local   │ config.properties         │
 └──────────────────────────────┘           └───────────────────────────┘
```

**Contenido de esta carpeta**

| Carpeta o archivo | Para qué sirve |
|---|---|
| `base_de_datos/00_crear_usuarios.sql` | Crea los usuarios de Oracle (se ejecuta una vez, en el servidor) |
| `base_de_datos/01_instalar_sistema.sql` | Crea tablas, paquetes, series de comprobantes y el primer administrador |
| `base_de_datos/01b_caja_reportes.sql` | Puntos de venta, caja con fondo fijo, barrido de las 23:59 y reportes (ejecutar justo después del 01) |
| `base_de_datos/01c_venta_con_caja.sql` | Actualiza las ventas para exigir caja abierta (ejecutar después del 01b) |
| `base_de_datos/02_datos_demo.sql` | Opcional: productos, clientes y un vendedor de ejemplo, solo para demostraciones |
| `base_de_datos/03_pruebas_caja_reportes_opcional.sql` | Opcional: prueba automática de caja y reportes (no deja datos) |
| `base_de_datos/99_desinstalar.sql` | Borra todo el sistema (para reinstalar desde cero) |
| `aplicacion/` | Lo que se copia a cada computadora de ventas |

---

## 1. Requisitos

- **Servidor:** Windows con **Oracle Database 21c Express Edition** instalado.
- **Computadoras de ventas:** Windows con **JDK 17 o superior**. No necesitan Oracle.
- Todas las computadoras en la **misma red local** (cable o wifi del mismo router).

## 2. Instalar la base de datos (en el servidor)

Usa **SQL Developer**. Abre cada archivo con *File > Open* y ejecútalo con **F5** (Run Script).

**Orden de scripts:** `00` (como SYSTEM) → `01` → `01b` → `01c` (como KEVIN) → `02` opcional.

> La versión web (v2) es la que exige abrir caja para vender y elegir punto de venta. La aplicación de escritorio de la v1 (Swing) no conoce estas reglas y ya no sirve para vender con este esquema.

**Paso A. Usuarios de Oracle**

1. Crea una conexión como `SYSTEM`, con **Service name = `XEPDB1`** (no `XE`).
2. Abre `00_crear_usuarios.sql`. Al inicio, en las dos líneas `DEFINE`, reemplaza `CAMBIAR` por las contraseñas de `KEVIN` y de `KEVIN_APP` (mínimo 8 caracteres, solo letras, números y `_ # $ . -`).
3. Ejecuta con F5. Al final debe mostrar los dos usuarios con estado `OPEN`.

**Paso B. El sistema**

1. Crea una conexión como `KEVIN` (con la contraseña del paso A), también con service name `XEPDB1`.
2. Abre `01_instalar_sistema.sql`. Edita las líneas `DEFINE` con los datos del **administrador**: su DNI, nombres, apellidos y una contraseña de al menos 6 caracteres.
3. Ejecuta con F5. La tabla final debe mostrar `TABLE 10 / 10`, `PACKAGE 6 / 6` y `PACKAGE BODY 6 / 6` (la columna `validos` igual a `total`).

**Paso C (opcional). Datos de demostración**

Con la conexión `KEVIN`, ejecuta `02_datos_demo.sql`. **No lo uses en un sistema real**, porque crea un vendedor con una clave conocida (`vendedor1` / `ventas123`).

> Después de instalar, vuelve a escribir `CAMBIAR` en las líneas `DEFINE` de los scripts, para no dejar contraseñas guardadas en los archivos.

## 3. Preparar la red (en el servidor)

Solo hace falta si las computadoras de ventas son distintas del servidor.

**3.1. Dirección IP fija.** Si el router le cambia la IP al servidor, las demás computadoras dejan de encontrarlo. Lo más simple es **reservar la IP** del servidor en el router (busca "reserva DHCP" o "DHCP estático" y asóciala a la computadora). Para ver la IP actual: abre una consola y escribe `ipconfig` (busca "Dirección IPv4").

**3.2. Abrir el puerto 1521 en el Firewall, solo para la red local.** Abre una consola **como administrador** y ejecuta:

```
netsh advfirewall firewall add rule name="Oracle XE 1521 (red local)" dir=in action=allow protocol=TCP localport=1521 remoteip=localsubnet
```

**3.3. Comprobar que llega desde otra computadora.** En una computadora de ventas, abre PowerShell y escribe (cambia la IP):

```
Test-NetConnection 192.168.1.10 -Port 1521
```

Debe mostrar `TcpTestSucceeded : True`.

Si muestra `False`:

1. Revisa el paso 3.2 y que ambas computadoras estén en la misma red.
2. En el servidor, escribe `lsnrctl status` y revisa en qué dirección escucha Oracle (`HOST=...`) y que aparezca el servicio `xepdb1`.
3. Si Oracle escucha solo en `127.0.0.1` o en un nombre que no corresponde a la IP del servidor, edita `listener.ora` (carpeta `network\admin` dentro del directorio de Oracle), pon la IP del servidor en `HOST`, reinicia con `lsnrctl stop` y `lsnrctl start`, y luego, como `SYSTEM`, ejecuta `ALTER SYSTEM REGISTER;`.

Esta parte depende de cada instalación de Oracle. Si no logras conectar, guarda la salida de `lsnrctl status`: sirve para diagnosticarlo.

## 4. Instalar la aplicación (en cada computadora de ventas)

1. Instala el **JDK 17 o superior**.
2. Copia la carpeta `aplicacion` a la computadora (por ejemplo a `C:\ComercialKevin`).
3. Abre `config.properties` con el Bloc de notas y completa:
   - `db.host`: la IP del servidor (o `localhost` si Oracle está en esa misma computadora).
   - `db.clave`: la contraseña que elegiste para `KEVIN_APP`.
4. Haz doble clic en **`iniciar_sistema.bat`**.

En la pantalla de inicio de sesión aparece abajo el servidor al que se conectará (`Servidor: 192.168.1.10:1521`). Ingresa con el administrador que creaste en el paso 2B.

## 5. Generar el archivo `comercial-kevin-1.0.jar` (una sola vez, en tu computadora de desarrollo)

**Opción A. Con Maven (incluida en el proyecto)**

1. En Eclipse, clic derecho sobre el proyecto > **Run As > Maven build...**
2. En *Goals* escribe `clean package` y pulsa **Run**.
3. El archivo queda en la carpeta `target` del proyecto: `comercial-kevin-1.0.jar`. Cópialo a la carpeta `aplicacion`.

**Opción B. Exportando desde Eclipse (si la opción A da problemas)**

1. Clic derecho sobre el proyecto > **Export... > Java > Runnable JAR file**.
2. *Launch configuration*: elige `Main`. *Library handling*: **Package required libraries into generated JAR**.
3. Escribe el nombre `comercial-kevin-1.0.jar` y guarda.

Si el sistema se vuelve a modificar, hay que generar el `.jar` de nuevo y reemplazarlo en cada computadora.

## 6. Respaldo de la base de datos

El servidor guarda **todos los datos del negocio**: conviene respaldarlos con regularidad (por ejemplo, cada noche) y guardar una copia **fuera de esa computadora** (disco externo o USB).

**Configuración, una sola vez.** Crea la carpeta `C:\respaldos_kevin` y, en SQL Developer como `SYSTEM` (servicio `XEPDB1`), ejecuta:

```sql
CREATE OR REPLACE DIRECTORY respaldo_dir AS 'C:\respaldos_kevin';
GRANT READ, WRITE ON DIRECTORY respaldo_dir TO kevin;
```

**Cada respaldo.** En una consola del servidor (te pedirá la contraseña de `KEVIN`):

```
expdp kevin@//localhost:1521/XEPDB1 schemas=KEVIN directory=respaldo_dir dumpfile=kevin_respaldo.dmp logfile=kevin_respaldo.log reuse_dumpfiles=yes
```

El archivo `kevin_respaldo.dmp` es la copia. Cada ejecución reemplaza el anterior: copia el archivo a otro lugar con la fecha en el nombre si quieres conservar varias versiones.

**Restaurar.** En un sistema recién instalado (pasos 2A y 2B), con el archivo `.dmp` en la carpeta de respaldo:

```
impdp kevin@//localhost:1521/XEPDB1 schemas=KEVIN directory=respaldo_dir dumpfile=kevin_respaldo.dmp table_exists_action=replace
```

Prueba la restauración al menos una vez, en otra computadora, antes de depender del respaldo.

## 7. Seguridad: lo mínimo recomendable

- **Cambia las contraseñas de ejemplo.** El administrador debe usar su propia contraseña (botón *Mi contraseña*). Si cargaste los datos de demostración, desactiva a `vendedor1` o cámbiale la clave.
- **El archivo `config.properties` contiene la contraseña de `KEVIN_APP`** en texto plano. Ese usuario solo puede ejecutar los paquetes del sistema, no leer ni modificar las tablas directamente, pero aun así no compartas el archivo fuera del negocio.
- **No abras el puerto 1521 a internet.** El sistema está pensado para la red local.
- Cada persona debe tener **su propio usuario** (pestaña Empleados): así el historial de ventas muestra quién vendió.

## 8. Problemas frecuentes

| Mensaje o síntoma | Causa probable | Qué hacer |
|---|---|---|
| "No se encontró el archivo config.properties" | El archivo no está junto al `.jar` | Cópialo a la misma carpeta |
| "No se pudo conectar con Oracle en…" | Servidor apagado, IP incorrecta o Firewall | Revisa los pasos 3.1 a 3.3 |
| "El servidor… no tiene el servicio XEPDB1" | `db.servicio` mal escrito, o Oracle no terminó de iniciar | Revisa `db.servicio`; en el servidor, `lsnrctl services` |
| "El usuario o la clave de Oracle son incorrectos" | `db.usuario` o `db.clave` mal escritos | Corrige `config.properties` |
| "No se encuentra el sistema en la base de datos o falta un permiso" | Falta `db.esquema=KEVIN` o los permisos de `KEVIN_APP` | Revisa `config.properties` y que el paso 2B terminó sin errores |
| "Usuario o contraseña incorrectos, o usuario inactivo" | Es la clave del **sistema** (la de Empleados), no la de Oracle | Pide al administrador que la restablezca |
| `iniciar_sistema.bat` dice que no encuentra Java | El JDK no está instalado o no está en el PATH | Instala el JDK 17 o superior |
| Al ejecutar `01_instalar_sistema.sql`: "El sistema ya está instalado" | Ya se instaló antes en este usuario | Para empezar de cero, usa el paso 9 |

## 9. Reinstalar desde cero

> **Esto borra todos los datos.** Haz antes un respaldo (sección 6).

1. Cierra la aplicación y las conexiones de SQL Developer abiertas con `KEVIN`.
2. Como `SYSTEM` (servicio `XEPDB1`), abre `99_desinstalar.sql`, cambia `'NO'` por `'SI'` en la línea `DEFINE confirmar` y ejecuta con F5.
3. Repite el paso 2 de esta guía (A y B).


## Seguridad: bloqueo de cuentas y auditoría

El sistema trae dos controles activados desde la instalación:

- **Bloqueo por intentos fallidos:** 5 contraseñas incorrectas seguidas bloquean la cuenta durante 15 minutos. Un administrador puede desbloquearla antes desde **Empleados** (botón del candado) o restableciendo su contraseña.
- **Auditoría:** cada creación o cambio de productos, clientes, categorías, empleados y anulaciones de ventas queda registrado (quién, cuándo, valor anterior y nuevo), incluso si alguien modifica los datos directamente en Oracle. Los intentos de inicio de sesión también quedan registrados. Se consultan en la versión web, menú **Auditoría** (solo administrador).

La duración del bloqueo y el número de intentos se cambian en `PKG_AUDITORIA_INT` (constantes `c_max_intentos` y `c_minutos_bloqueo`).
