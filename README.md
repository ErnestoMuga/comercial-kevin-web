# Comercial Kevin: versión web (v2)

Interfaz web del sistema de ventas, hecha con **Spring Boot + Thymeleaf + Bootstrap**, y la pantalla de **Nueva venta** hecha con **React**.
La base de datos y los paquetes PL/SQL de Oracle son **los mismos de la versión de escritorio**: no se modifican.

## Qué incluye

- **Inicio de sesión** validado por `pkg_seguridad.login` en Oracle (sesión web, roles y protección CSRF con Spring Security).
- **Menú lateral** con todos los módulos del sistema.
- **Nueva venta** (React): buscador de productos, carrito, cliente identificado por documento (se puede registrar en el momento), boleta o factura (solo RUC), medio de pago, monto recibido y vuelto. Al cobrar se registra todo en **una sola transacción** y se muestra el ticket armado por Oracle.
- **Comprobante A4** profesional (botón en el detalle de la venta y al terminar de cobrar): datos del negocio, cliente, tabla de productos, totales, monto en letras y marca de ANULADO. Se imprime o se guarda como PDF desde el navegador. Los datos del negocio (nombre, RUC, dirección, teléfono) se editan en `application.properties`, sección `negocio.*`. Sigue existiendo el ticket de 44 columnas armado por Oracle.
- **Historial de ventas**: filtro por fechas y estado, detalle de cada venta, ticket imprimible y anulación (solo administrador, devuelve el stock). El vendedor solo ve sus ventas.
- **Productos**: listar, buscar por código o nombre, filtrar por categoría y estado, crear, editar, activar o desactivar, e ingreso de stock.
- **Clientes**: listar, buscar por nombre o documento (DNI, RUC o carné de extranjería), registrar, editar y activar o desactivar.
- **Categorías** (solo administrador): crear, renombrar y activar o desactivar. Oracle no deja desactivar una categoría con productos activos.
- **Empleados** (solo administrador): crear, editar datos y rol, activar o desactivar, y restablecer contraseñas.
- **Auditoría** (solo administrador): cambios de datos (quién, cuándo, valor anterior y nuevo, incluidos los hechos directamente en Oracle) y registro de accesos al sistema.
- **Bloqueo de cuentas**: 5 contraseñas incorrectas seguidas bloquean la cuenta 15 minutos; el administrador la desbloquea desde Empleados.
- **Mi contraseña**: cada empleado puede cambiar la suya.
- **Permisos por rol**: se validan en Spring Security y otra vez dentro de Oracle.

| Módulo | Administrador | Vendedor |
|---|---|---|
| Productos | Todo | Solo consulta |
| Clientes | Todo | Consultar, registrar y editar (no activar ni desactivar) |
| Categorías | Todo | No ve el módulo |
| Empleados | Todo | No ve el módulo |
| Nueva venta | Todo | Todo |
| Historial | Todas las ventas, puede anular | Solo sus ventas |
| Auditoría | Todo | No ve el módulo |

## Requisitos

- JDK 17 o superior.
- Oracle con el sistema instalado (scripts de la versión de escritorio o de la carpeta de instalación), **actualizado con `13_auditoria_acceso.sql`** y los paquetes 04, 06, 08 y 10 de la actualización de auditoría. Sin eso, la pantalla de Empleados y la de Auditoría no funcionan.
- Internet la primera vez, para que Maven descargue las dependencias. Bootstrap ya viene incluido en el proyecto (funciona sin internet).

## Ejecutarlo en Visual Studio Code

1. Instala **JDK 17 o superior** y **Visual Studio Code**.
2. **File > Open Folder** y elige la carpeta `comercial-kevin-web` (la que tiene `pom.xml`).
3. VS Code ofrecerá instalar las extensiones recomendadas (**Extension Pack for Java** y **Spring Boot Extension Pack**): acepta. Espera a que abajo termine de cargar el proyecto y descargar dependencias (la primera vez tarda).
4. Revisa la conexión en `src/main/resources/application.properties` (sección `db.*`). Valores por defecto: `localhost`, usuario `kevin`, clave `Kevin2026`, esquema `KEVIN`.
5. Pulsa **F5** (o el botón Run de *Run and Debug* > «Comercial Kevin (web)»).
6. Abre **http://localhost:8080** e inicia sesión (por ejemplo, `admin`).

Para generar el .jar desde VS Code: panel **Maven** (barra lateral) > comercial-kevin-web > Lifecycle > `package`.
Si cambias algo y no se refleja, usa **Ctrl+Shift+P > Java: Clean Java Language Server Workspace**.

Tareas de React (Ctrl+Shift+P > **Tasks: Run Task**; requieren Node.js LTS): instalar dependencias, compilar pantalla de venta y modo desarrollo.

## Cambiar la conexión sin editar el proyecto

Crea un archivo `application.properties` en la carpeta desde donde ejecutas el programa, solo con los valores que quieras cambiar, o usa variables de entorno:

| Valor | Propiedad | Variable de entorno |
|---|---|---|
| Servidor Oracle | `db.host` | `DB_HOST` |
| Puerto | `db.puerto` | `DB_PUERTO` |
| Servicio | `db.servicio` | `DB_SERVICIO` |
| Usuario de Oracle | `db.usuario` | `DB_USUARIO` |
| Clave | `db.clave` | `DB_CLAVE` |
| Esquema dueño | `db.esquema` | `DB_ESQUEMA` |

Con el usuario limitado de la instalación en red: `db.usuario=kevin_app`, la clave de `KEVIN_APP` y `db.esquema=KEVIN`.

## Generar un .jar y usarlo desde otras computadoras

```
mvn clean package
java -jar target/comercial-kevin-web-2.0.0.jar
```

Las computadoras de ventas **no instalan nada**: abren el navegador en `http://IP-DEL-SERVIDOR:8080`.
En el servidor hay que permitir el puerto 8080 en el Firewall, solo para la red local (consola como administrador):

```
netsh advfirewall firewall add rule name="Comercial Kevin web 8080" dir=in action=allow protocol=TCP localport=8080 remoteip=localsubnet
```

Si se publica fuera de la red local, hay que usar HTTPS.

## Estructura

```
src/main/java/kevin/web/
  config/        SeguridadConfig (rutas protegidas, login, logout)
  seguridad/     Proveedor de autenticación que llama a Oracle, usuario de la sesión
  controlador/   Login, productos, clientes, categorías, empleados, ventas y cambio de contraseña
  api/           Servicios JSON de la pantalla de venta (React)
  repositorio/   Llamadas a los paquetes PL/SQL (JDBC), igual que los DAO de la versión de escritorio
  modelo/        Producto, Categoria, Cliente, EmpleadoDetalle y datos de ventas
  util/          Formato de números y traducción de errores de Oracle
frontend/          Código React de Nueva venta (Vite)
src/main/resources/
  templates/     Páginas Thymeleaf (layout, login y una carpeta por módulo)
  static/        Estilos propios, scripts y Bootstrap
  application.properties
```

## La pantalla de venta (React)

El código fuente está en la carpeta `frontend/` y **ya viene compilado** en `src/main/resources/static/venta/`.
Para usar o ejecutar el sistema **no necesitas Node.js**. Solo lo necesitas si quieres modificar esa pantalla:

```
cd frontend
npm install
npm run build      (vuelve a generar static/venta)
```

Instala Node.js LTS desde https://nodejs.org (solo en la computadora donde programas, no en las de ventas).
Después de `npm run build`, reinicia la aplicación (F5) y recarga el navegador con Ctrl+F5.

Cómo se comunica con el servidor: React llama a `/api/productos`, `/api/clientes/documento`, `/api/clientes` y `/api/ventas`
(`kevin.web.api.VentaApiController`), que a su vez llaman a `pkg_venta`. React nunca envía precios: Oracle usa los de la tabla.


## Puntos de venta y caja

- **Puntos de venta**: el ADMIN fija cuántos hay (por defecto 1, "Caja 1") en *Puntos de venta*. Con más de uno, el
  inicio de sesión pregunta en cuál se trabaja. Cada punto tiene su caja.
- **Mi caja**: para **vender hay que tener la caja abierta**; todo lo demás se puede hacer sin caja.
  Se abre con el fondo fijo (S/ 100, editable por el ADMIN). Si el mismo día otro vendedor abre después,
  la caja arranca con el efectivo con que cerró el anterior. Al cerrar se cuenta el efectivo y se calcula la diferencia.
- **Cerrar sesión**: no se permite con la caja abierta.
- **23:59**: un job de Oracle vacía la caja (el excedente queda como *retiro* y la caja vuelve al fondo fijo).
  Los retiros se ven en *Cierres de caja* (ADMIN). El ADMIN puede forzar el cierre de una caja olvidada.
- **Cierres de caja**: historial y detalle imprimible.
- **Reportes** (solo ADMIN): ventas por día, medio de pago, vendedor, top productos, stock bajo.
- Requiere en Oracle: `13_auditoria_acceso.sql`, luego `15_caja_reportes.sql` y `08_paquete_venta.sql`.


---
## Versión 3.1: módulo de reportes PDF
Ver `GUIA_REPORTES_PDF.md` (instalación de los scripts 18 a 20 y uso de los 35 reportes).
# Módulo de reportes en PDF — Comercial Kevin (versión 3.1)

Esta versión agrega **35 reportes en PDF** dentro del sistema: se ven incrustados en la página y se pueden descargar.
Incluye todo el proyecto web (con el menú de usuario, el menú lateral y el modal de confirmación ya integrados).

| Categoría | Cantidad | Cómo están hechos |
|---|---|---|
| Básicos | 10 | Consultas de **una sola tabla** con funciones (`UPPER`, `ROUND`, `SUM`, `AVG`, `TO_CHAR`, `RATIO_TO_REPORT`…) — `PKG_REP_BASICOS` |
| Específicos | 10 | Consultas de **varias tablas** con lógica propia (rankings, `LAG`, comparativos) — `PKG_REP_ESPECIFICOS` |
| Complejos | 10 | **Programas PL/SQL** (procedimientos, funciones, cursores, colecciones, excepciones, SQL dinámico) — `PKG_REP_COMPLEJOS` |
| De control | 5 | Nacen de **5 disparadores (triggers)** que llenan tablas `CTRL_*`; el reporte usa una **tabla temporal**, procedimientos y funciones — `PKG_REP_CONTROL` |

## 1. Instalación en la base de datos (SQL Developer, usuario KEVIN, servicio `_tp` con wallet)

Ejecuta cada archivo de la carpeta `base_de_datos` con **F5** (Ejecutar script), en este orden:

1. `17_perfil.sql` — solo si aún no lo ejecutaste (menú de usuario).
2. `18_reportes_instalar.sql` — crea la tabla temporal, las 5 tablas de control, los 5 triggers y los 4 paquetes de reportes.
   Al final aparece una lista: los 4 paquetes + `PKG_REP_UTIL` y los 5 triggers deben salir **VALID**.
3. `19_datos_demo_historicos.sql` — *(recomendado para la exposición)* carga 5 años de datos ficticios (≈12 mil ventas, 40 productos, 60 clientes, 5 vendedores históricos). Tarda de 1 a 3 minutos. **No modifica tus datos reales.**
4. `20_pruebas_reportes.sql` — ejecuta los 35 reportes y los triggers. Debe terminar con **«35 de 35 reportes correctos»**.

Si algún paquete sale INVALID o algún reporte da ERROR, ejecuta `SELECT * FROM user_errors ORDER BY name, sequence;` y envíame el resultado.

Para borrar los datos demo: `19b_borrar_datos_demo.sql`. Para quitar todo el módulo: `98_desinstalar_reportes.sql`.

> Si ves caracteres raros en las tildes: Tools > Preferences > Environment > Encoding = **UTF-8** y vuelve a abrir el archivo.

## 2. Aplicación (tu computadora y la VM)

1. Extrae este zip en una carpeta nueva (por ejemplo `C:\Users\User\Downloads\comercial-kevin-web`).
2. Compila: `cd` a esa carpeta y ejecuta `mvn clean package -DskipTests` (un comando por vez). Maven descargará la librería de PDF (OpenPDF) la primera vez.
3. Sube `target\comercial-kevin-web-2.0.0.jar` a la VM con los **mismos comandos `scp` que usaste en la actualización anterior** (destino `/opt/kevin/comercial-kevin-web.jar`) y reinicia: `sudo systemctl restart kevin`.
4. Entra al sistema: en el menú lateral aparece **Reportes → Reportes PDF**.

## 3. Cómo se usa

- Menú **Reportes PDF**: pestañas por categoría (Básicos, Específicos, Complejos, De control).
- Al abrir un reporte se ve el **PDF incrustado**; arriba están los filtros de fechas (atajos de 7, 30, 90 días y este año) y el botón **Descargar PDF**.
- **Administrador:** ve los 35. **Vendedor:** ve solo B01 a B05 (catálogo, stock bajo, inventario, clientes). Oracle también lo valida dentro de cada procedimiento.
- Cada PDF lleva encabezado (negocio, título, período, fecha de emisión, usuario), tabla con filas alternadas, semáforos de color y «Página X de Y». Máximo 2,000 filas por PDF.

## 4. Los 35 reportes

### Básicos (una tabla)
| Código | Reporte | Quién | Usa fechas |
|---|---|---|---|
| B01 | Catálogo de productos activos | Todos | No |
| B02 | Productos con stock bajo o agotado | Todos | No |
| B03 | Resumen de inventario por unidad de medida | Todos | No |
| B04 | Directorio de clientes activos | Todos | No |
| B05 | Clientes por tipo de documento | Todos | No |
| B06 | Personal del sistema | Solo administrador | No |
| B07 | Ventas por día | Solo administrador | Sí |
| B08 | Ventas por mes con IGV | Solo administrador | Sí |
| B09 | Medios de pago utilizados | Solo administrador | Sí |
| B10 | Accesos al sistema por resultado | Solo administrador | Sí |

### Específicos (varias tablas)
| Código | Reporte | Quién | Usa fechas |
|---|---|---|---|
| E01 | Vendedores que superaron sus propias ventas (últimos 5 años) | Solo administrador | No |
| E02 | Ranking de vendedores | Solo administrador | Sí |
| E03 | Los 20 productos más vendidos | Solo administrador | Sí |
| E04 | Ventas por categoría | Solo administrador | Sí |
| E05 | Los 20 mejores clientes | Solo administrador | Sí |
| E06 | Ventas de cada vendedor por medio de pago | Solo administrador | Sí |
| E07 | Comprobantes por tipo y serie | Solo administrador | Sí |
| E08 | Ventas anuladas | Solo administrador | Sí |
| E09 | Productos sin ventas en el período | Solo administrador | Sí |
| E10 | Cierres de caja por cajero y punto de venta | Solo administrador | Sí |

### Complejos (PL/SQL)
| Código | Reporte | Quién | Usa fechas |
|---|---|---|---|
| K01 | Clasificación ABC de productos (Pareto) | Solo administrador | Sí |
| K02 | Sugerencia de reposición de inventario | Solo administrador | No |
| K03 | Flujo diario de ventas con acumulado y media móvil | Solo administrador | Sí |
| K04 | Comisiones de vendedores por tramos | Solo administrador | Sí |
| K05 | Cuadre de cajas con semáforo | Solo administrador | Sí |
| K06 | Rotación de inventario por categoría | Solo administrador | Sí |
| K07 | Segmentación de clientes (recencia, frecuencia, monto) | Solo administrador | Sí |
| K08 | Tendencia y proyección de ventas | Solo administrador | Sí |
| K09 | Kardex valorizado | Solo administrador | Sí |
| K10 | Conciliación de ventas | Solo administrador | Sí |

### De control (disparadores)
| Código | Reporte | Quién | Usa fechas |
|---|---|---|---|
| C01 | Control de cambios de precio | Solo administrador | Sí |
| C02 | Control de anulaciones por vendedor | Solo administrador | Sí |
| C03 | Control de stock crítico | Solo administrador | Sí |
| C04 | Control de diferencias de caja | Solo administrador | Sí |
| C05 | Control de ventas de monto atípico | Solo administrador | Sí |

## 5. Controles de PL/SQL que usan los reportes complejos

| Reporte | Controles |
|---|---|
| K01 ABC | Cursor explícito (`OPEN` / `FETCH` / `EXIT WHEN` / `CLOSE`), `%ROWTYPE`, `IF / ELSIF`, función propia |
| K02 Reposición | `FOR` con cursor, excepción predefinida `ZERO_DIVIDE`, `CASE`, constantes |
| K03 Flujo diario | Colección *index-by*, `WHILE`, `FOR` anidado, `EXISTS` |
| K04 Comisiones | Registros (`RECORD`), *nested table* de registros, subprograma local, bucles anidados |
| K05 Cuadre de cajas | Excepción propia (`RAISE` y `WHEN`), bloque anidado dentro del bucle, `DECODE` |
| K06 Rotación | SQL dinámico (`EXECUTE IMMEDIATE … INTO … USING`) |
| K07 Segmentación | `BULK COLLECT … LIMIT`, `FORALL`, registros |
| K08 Proyección | `VARRAY`, regresión lineal por mínimos cuadrados |
| K09 Kardex | Cursores anidados, uno con parámetro, `EXIT` de bucles |
| K10 Conciliación | Funciones privadas, `SQL%ROWCOUNT`, parámetros `OUT` |

## 6. Disparadores de control

| Trigger | Tabla vigilada | Cuándo se dispara | Tabla de control | Reporte |
|---|---|---|---|---|
| `TRG_CTRL_PRECIO` | PRODUCTO | cambia `precio_venta` | `CTRL_CAMBIO_PRECIO` | C01 |
| `TRG_CTRL_ANULACION` | VENTA | una venta pasa a ANULADA | `CTRL_ANULACION` | C02 |
| `TRG_CTRL_STOCK_CRITICO` | PRODUCTO | el stock baja y queda en o bajo el mínimo | `CTRL_STOCK_CRITICO` | C03 |
| `TRG_CTRL_CAJA_DIFERENCIA` | CAJA | se cierra una caja con diferencia | `CTRL_CAJA_DIFERENCIA` | C04 |
| `TRG_CTRL_VENTA_ATIPICA` | VENTA | el total llega al umbral (S/ 500; editable en `CONFIGURACION`, clave `UMBRAL_VENTA`) | `CTRL_VENTA_ATIPICA` | C05 |

Funcionan solos: al cambiar un precio, anular una venta o cerrar una caja con diferencia desde el sistema, el registro aparece en el reporte correspondiente.

## 7. Notas importantes

- La **escala de comisiones** de K04 (1 %, 2 % y 3 % por tramos de S/ 2,000 y S/ 5,000) es **referencial**; se puede cambiar en el paquete `PKG_REP_COMPLEJOS`.
- Los datos demo usan series de comprobante `B000` / `F000` para no chocar con tus numeraciones reales, y los vendedores `hist_*` **no pueden iniciar sesión** (su clave es aleatoria).
- E01 («vendedores que superaron sus propias ventas») mira siempre el año actual y los 4 anteriores, sin importar el rango de fechas.
- Los reportes viejos (pestaña **Reportes** del administrador) siguen funcionando igual.
