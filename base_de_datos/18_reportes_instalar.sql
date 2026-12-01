-- =====================================================================
-- Comercial Kevin - Sistema de Ventas
-- 18_reportes_instalar.sql        MODULO DE REPORTES (35 reportes en PDF)
--
-- Conexion: usuario KEVIN (dueno del esquema), con F5 / "Ejecutar script".
-- Orden: despues de 01, 01b, 01c (y 17_perfil si lo usas).
-- Es seguro repetirlo: si algo falla, corrige y vuelve a ejecutarlo completo.
--
-- Crea:
--   * Tabla temporal global TMP_REP (apoyo de los reportes complejos y de control)
--   * 5 tablas de control (CTRL_*) que llenan 5 disparadores (triggers)
--   * PKG_REP_UTIL        funciones y validaciones comunes
--   * PKG_REP_BASICOS     10 reportes basicos      (1 tabla + funciones)
--   * PKG_REP_ESPECIFICOS 10 reportes especificos  (varias tablas)
--   * PKG_REP_COMPLEJOS   10 reportes complejos    (programas PL/SQL)
--   * PKG_REP_CONTROL      5 reportes de control   (disparadores + tabla temporal)
-- Si ves caracteres raros en las tildes: Tools > Preferences > Environment >
-- Encoding = UTF-8 y vuelve a abrir el archivo.
-- =====================================================================

SET DEFINE OFF
SET SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- 1) Tablas (se crean solo si no existen)
-- ---------------------------------------------------------------------
DECLARE
  v_n NUMBER;

  PROCEDURE crear (p_tabla IN VARCHAR2, p_ddl IN VARCHAR2) IS
  BEGIN
    SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = UPPER(p_tabla);
    IF v_n = 0 THEN
      EXECUTE IMMEDIATE p_ddl;
      DBMS_OUTPUT.PUT_LINE('Tabla creada: ' || UPPER(p_tabla));
    END IF;
  END crear;
BEGIN
  -- Tabla temporal: los datos duran lo que dura la sesion; cada reporte la limpia al empezar
  crear('tmp_rep',
    'CREATE GLOBAL TEMPORARY TABLE tmp_rep (
       orden NUMBER,
       t1 VARCHAR2(200), t2 VARCHAR2(200), t3 VARCHAR2(200), t4 VARCHAR2(200),
       n1 NUMBER, n2 NUMBER, n3 NUMBER, n4 NUMBER, n5 NUMBER, n6 NUMBER,
       f1 DATE, f2 DATE
     ) ON COMMIT PRESERVE ROWS');

  crear('ctrl_cambio_precio',
    'CREATE TABLE ctrl_cambio_precio (
       id_control       NUMBER GENERATED ALWAYS AS IDENTITY,
       fecha            TIMESTAMP DEFAULT CAST(SYSTIMESTAMP AT TIME ZONE ''America/Lima'' AS TIMESTAMP) NOT NULL,
       id_producto      NUMBER        NOT NULL,
       precio_anterior  NUMBER(10,2)  NOT NULL,
       precio_nuevo     NUMBER(10,2)  NOT NULL,
       usuario_bd       VARCHAR2(128),
       CONSTRAINT pk_ctrl_cambio_precio PRIMARY KEY (id_control))');

  crear('ctrl_anulacion',
    'CREATE TABLE ctrl_anulacion (
       id_control   NUMBER GENERATED ALWAYS AS IDENTITY,
       fecha        TIMESTAMP DEFAULT CAST(SYSTIMESTAMP AT TIME ZONE ''America/Lima'' AS TIMESTAMP) NOT NULL,
       id_venta     NUMBER        NOT NULL,
       total        NUMBER(12,2)  NOT NULL,
       id_vendedor  NUMBER        NOT NULL,
       id_anula     NUMBER,
       motivo       VARCHAR2(200),
       minutos      NUMBER(10),
       CONSTRAINT pk_ctrl_anulacion PRIMARY KEY (id_control))');

  crear('ctrl_stock_critico',
    'CREATE TABLE ctrl_stock_critico (
       id_control        NUMBER GENERATED ALWAYS AS IDENTITY,
       fecha             TIMESTAMP DEFAULT CAST(SYSTIMESTAMP AT TIME ZONE ''America/Lima'' AS TIMESTAMP) NOT NULL,
       id_producto       NUMBER        NOT NULL,
       stock_anterior    NUMBER(12,3)  NOT NULL,
       stock_resultante  NUMBER(12,3)  NOT NULL,
       stock_minimo      NUMBER(12,3)  NOT NULL,
       CONSTRAINT pk_ctrl_stock_critico PRIMARY KEY (id_control))');

  crear('ctrl_caja_diferencia',
    'CREATE TABLE ctrl_caja_diferencia (
       id_control      NUMBER GENERATED ALWAYS AS IDENTITY,
       fecha           TIMESTAMP DEFAULT CAST(SYSTIMESTAMP AT TIME ZONE ''America/Lima'' AS TIMESTAMP) NOT NULL,
       id_caja         NUMBER        NOT NULL,
       id_empleado     NUMBER        NOT NULL,
       id_punto_venta  NUMBER,
       esperado        NUMBER(12,2),
       contado         NUMBER(12,2),
       diferencia      NUMBER(12,2)  NOT NULL,
       observacion     VARCHAR2(200),
       CONSTRAINT pk_ctrl_caja_diferencia PRIMARY KEY (id_control))');

  crear('ctrl_venta_atipica',
    'CREATE TABLE ctrl_venta_atipica (
       id_control   NUMBER GENERATED ALWAYS AS IDENTITY,
       fecha        TIMESTAMP DEFAULT CAST(SYSTIMESTAMP AT TIME ZONE ''America/Lima'' AS TIMESTAMP) NOT NULL,
       id_venta     NUMBER        NOT NULL,
       id_empleado  NUMBER        NOT NULL,
       id_cliente   NUMBER        NOT NULL,
       total        NUMBER(12,2)  NOT NULL,
       umbral       NUMBER(12,2)  NOT NULL,
       CONSTRAINT pk_ctrl_venta_atipica PRIMARY KEY (id_control))');

  -- Parametro: desde que monto una venta se considera atipica (editable)
  SELECT COUNT(*) INTO v_n FROM configuracion WHERE clave = 'UMBRAL_VENTA';
  IF v_n = 0 THEN
    INSERT INTO configuracion (clave, valor, descripcion)
    VALUES ('UMBRAL_VENTA', '500', 'Monto (S/) desde el cual una venta se registra como atipica en el control');
  END IF;
  COMMIT;
END;
/

-- ---------------------------------------------------------------------
-- 2) PKG_REP_UTIL: funciones y validaciones comunes
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_rep_util AS
  -- Fecha de hoy en hora de Lima (el servidor de la nube trabaja en UTC)
  FUNCTION hoy RETURN DATE;
  -- Verifica que el empleado exista y este activo; si p_solo_admin, que sea ADMIN
  PROCEDURE validar (p_id_empleado IN NUMBER, p_solo_admin IN BOOLEAN);
  -- Clasificacion ABC segun el porcentaje acumulado de ventas
  FUNCTION clasificar_abc (p_pct_acumulado IN NUMBER) RETURN VARCHAR2;
  -- Nivel de alerta segun el porcentaje de variacion de un precio
  FUNCTION nivel_variacion (p_pct IN NUMBER) RETURN VARCHAR2;
  -- Monto desde el cual una venta es atipica (tabla CONFIGURACION, clave UMBRAL_VENTA; 500 por defecto)
  FUNCTION umbral_venta RETURN NUMBER;
  -- Semaforo segun una cantidad y dos limites
  FUNCTION semaforo (p_valor IN NUMBER, p_limite_amarillo IN NUMBER, p_limite_rojo IN NUMBER) RETURN VARCHAR2;
END pkg_rep_util;
/

CREATE OR REPLACE PACKAGE BODY pkg_rep_util AS

  FUNCTION hoy RETURN DATE IS
    v_hoy DATE;
  BEGIN
    SELECT TRUNC(CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS DATE)) INTO v_hoy FROM dual;
    RETURN v_hoy;
  END hoy;

  PROCEDURE validar (p_id_empleado IN NUMBER, p_solo_admin IN BOOLEAN) IS
    v_rol empleado.rol%TYPE;
  BEGIN
    BEGIN
      SELECT rol INTO v_rol FROM empleado WHERE id_empleado = p_id_empleado AND estado = 'A';
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20120, 'Empleado no válido o inactivo.');
    END;
    IF p_solo_admin AND v_rol <> 'ADMIN' THEN
      raise_application_error(-20121, 'Este reporte solo puede consultarlo el administrador.');
    END IF;
  END validar;

  FUNCTION clasificar_abc (p_pct_acumulado IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_pct_acumulado <= 80 THEN
      RETURN 'A';
    ELSIF p_pct_acumulado <= 95 THEN
      RETURN 'B';
    ELSE
      RETURN 'C';
    END IF;
  END clasificar_abc;

  FUNCTION nivel_variacion (p_pct IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
             WHEN ABS(NVL(p_pct, 0)) >= 25 THEN 'ALTO'
             WHEN ABS(NVL(p_pct, 0)) >= 10 THEN 'MEDIO'
             ELSE 'NORMAL'
           END;
  END nivel_variacion;

  FUNCTION umbral_venta RETURN NUMBER IS
    v_valor NUMBER;
  BEGIN
    SELECT TO_NUMBER(valor) INTO v_valor FROM configuracion WHERE clave = 'UMBRAL_VENTA';
    RETURN v_valor;
  EXCEPTION
    WHEN OTHERS THEN
      RETURN 500;
  END umbral_venta;

  FUNCTION semaforo (p_valor IN NUMBER, p_limite_amarillo IN NUMBER, p_limite_rojo IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
             WHEN p_valor >= p_limite_rojo THEN 'ROJO'
             WHEN p_valor >= p_limite_amarillo THEN 'AMARILLO'
             ELSE 'VERDE'
           END;
  END semaforo;

END pkg_rep_util;
/

-- ---------------------------------------------------------------------
-- 3) Disparadores (triggers) que alimentan los reportes de control
--    Funcionan solos: cada vez que el sistema hace el cambio, el trigger deja la huella.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_ctrl_precio
AFTER UPDATE OF precio_venta ON producto
FOR EACH ROW
WHEN (OLD.precio_venta <> NEW.precio_venta)
BEGIN
  INSERT INTO ctrl_cambio_precio (id_producto, precio_anterior, precio_nuevo, usuario_bd)
  VALUES (:NEW.id_producto, :OLD.precio_venta, :NEW.precio_venta, SYS_CONTEXT('USERENV', 'SESSION_USER'));
END;
/

CREATE OR REPLACE TRIGGER trg_ctrl_stock_critico
AFTER UPDATE OF stock_actual ON producto
FOR EACH ROW
WHEN (NEW.stock_actual <= NEW.stock_minimo AND NEW.stock_actual < OLD.stock_actual)
BEGIN
  INSERT INTO ctrl_stock_critico (id_producto, stock_anterior, stock_resultante, stock_minimo)
  VALUES (:NEW.id_producto, :OLD.stock_actual, :NEW.stock_actual, :NEW.stock_minimo);
END;
/

CREATE OR REPLACE TRIGGER trg_ctrl_anulacion
AFTER UPDATE OF estado ON venta
FOR EACH ROW
WHEN (NEW.estado = 'ANULADA' AND OLD.estado <> 'ANULADA')
DECLARE
  v_min NUMBER;
BEGIN
  v_min := ROUND((CAST(NVL(:NEW.fecha_anulacion, :NEW.fecha_venta) AS DATE)
                  - CAST(:NEW.fecha_venta AS DATE)) * 1440);
  INSERT INTO ctrl_anulacion (id_venta, total, id_vendedor, id_anula, motivo, minutos)
  VALUES (:NEW.id_venta, :NEW.total, :NEW.id_empleado, :NEW.id_empleado_anula,
          SUBSTR(:NEW.motivo_anulacion, 1, 200), v_min);
END;
/

CREATE OR REPLACE TRIGGER trg_ctrl_caja_diferencia
AFTER UPDATE OF estado ON caja
FOR EACH ROW
WHEN (NEW.estado = 'CERRADA' AND OLD.estado = 'ABIERTA' AND NVL(NEW.diferencia, 0) <> 0)
BEGIN
  INSERT INTO ctrl_caja_diferencia (id_caja, id_empleado, id_punto_venta, esperado, contado, diferencia, observacion)
  VALUES (:NEW.id_caja, :NEW.id_empleado, :NEW.id_punto_venta, :NEW.efectivo_esperado,
          :NEW.efectivo_contado, :NEW.diferencia, SUBSTR(:NEW.observacion, 1, 200));
END;
/

CREATE OR REPLACE TRIGGER trg_ctrl_venta_atipica
AFTER UPDATE OF total ON venta
FOR EACH ROW
WHEN (NEW.total <> OLD.total)
DECLARE
  v_umbral NUMBER := pkg_rep_util.umbral_venta;
BEGIN
  IF :NEW.total >= v_umbral THEN
    INSERT INTO ctrl_venta_atipica (id_venta, id_empleado, id_cliente, total, umbral)
    VALUES (:NEW.id_venta, :NEW.id_empleado, :NEW.id_cliente, :NEW.total, v_umbral);
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 4) PKG_REP_BASICOS: 10 reportes basicos (consultas de UNA tabla con funciones)
--    B01-B05: los puede ver cualquier empleado.  B06-B10: solo administrador.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_rep_basicos AS
  PROCEDURE b01 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE b02 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE b03 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE b04 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE b05 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE b06 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE b07 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE b08 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE b09 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE b10 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
END pkg_rep_basicos;
/

CREATE OR REPLACE PACKAGE BODY pkg_rep_basicos AS

  -- B01 Catalogo de productos activos (tabla PRODUCTO)
  PROCEDURE b01 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, FALSE);
    OPEN p_cursor FOR
      SELECT p.codigo                          AS "Código",
             UPPER(p.nombre)                   AS "Producto",
             p.unidad_medida                   AS "Unidad",
             p.precio_venta                    AS "Precio (S/)",
             ROUND(p.precio_venta / 1.18, 2)   AS "Valor sin IGV (S/)",
             p.stock_actual                    AS "Stock",
             p.stock_minimo                    AS "Stock mínimo"
        FROM producto p
       WHERE p.estado = 'A'
       ORDER BY p.nombre;
  END b01;

  -- B02 Productos con stock bajo o agotado (tabla PRODUCTO)
  PROCEDURE b02 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, FALSE);
    OPEN p_cursor FOR
      SELECT p.codigo                                  AS "Código",
             p.nombre                                  AS "Producto",
             p.unidad_medida                           AS "Unidad",
             p.stock_actual                            AS "Stock actual",
             p.stock_minimo                            AS "Stock mínimo",
             p.stock_minimo - p.stock_actual           AS "Faltante",
             CASE WHEN p.stock_actual = 0 THEN 'AGOTADO' ELSE 'BAJO' END AS "Situación"
        FROM producto p
       WHERE p.estado = 'A'
         AND p.stock_actual <= p.stock_minimo
       ORDER BY p.stock_actual - p.stock_minimo, p.nombre;
  END b02;

  -- B03 Resumen del inventario por unidad de medida (tabla PRODUCTO, funciones de grupo)
  PROCEDURE b03 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, FALSE);
    OPEN p_cursor FOR
      SELECT p.unidad_medida                                AS "Unidad",
             COUNT(*)                                       AS "Productos",
             SUM(p.stock_actual)                            AS "Stock total",
             ROUND(AVG(p.precio_venta), 2)                  AS "Precio promedio (S/)",
             MIN(p.precio_venta)                            AS "Precio mínimo (S/)",
             MAX(p.precio_venta)                            AS "Precio máximo (S/)",
             ROUND(SUM(p.stock_actual * p.precio_venta), 2) AS "Valor del inventario (S/)"
        FROM producto p
       WHERE p.estado = 'A'
       GROUP BY p.unidad_medida
       ORDER BY 1;
  END b03;

  -- B04 Directorio de clientes activos (tabla CLIENTE)
  PROCEDURE b04 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, FALSE);
    OPEN p_cursor FOR
      SELECT c.tipo_documento                 AS "Tipo",
             c.numero_documento               AS "Documento",
             INITCAP(c.nombre_razon_social)   AS "Cliente",
             NVL(c.telefono, '-')             AS "Teléfono",
             NVL(c.direccion, '-')            AS "Dirección"
        FROM cliente c
       WHERE c.estado = 'A'
       ORDER BY c.nombre_razon_social;
  END b04;

  -- B05 Clientes por tipo de documento, con porcentaje (tabla CLIENTE, funcion analitica)
  PROCEDURE b05 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, FALSE);
    OPEN p_cursor FOR
      SELECT c.tipo_documento                                         AS "Tipo de documento",
             COUNT(*)                                                 AS "Clientes",
             SUM(CASE WHEN c.estado = 'A' THEN 1 ELSE 0 END)          AS "Activos",
             ROUND(RATIO_TO_REPORT(COUNT(*)) OVER () * 100, 1)        AS "% del total"
        FROM cliente c
       GROUP BY c.tipo_documento
       ORDER BY 2 DESC;
  END b05;

  -- B06 Personal del sistema (tabla EMPLEADO)
  PROCEDURE b06 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT e.usuario                                AS "Usuario",
             INITCAP(e.nombres || ' ' || e.apellidos) AS "Nombre completo",
             e.dni                                    AS "DNI",
             NVL(e.telefono, '-')                     AS "Teléfono",
             e.rol                                    AS "Rol",
             DECODE(e.estado, 'A', 'ACTIVO', 'INACTIVO') AS "Estado"
        FROM empleado e
       ORDER BY e.rol, e.apellidos, e.nombres;
  END b06;

  -- B07 Ventas por dia (tabla VENTA)
  PROCEDURE b07 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT TRUNC(v.fecha_venta)       AS "Fecha",
             COUNT(*)                   AS "N.º de ventas",
             SUM(v.total)               AS "Total (S/)",
             ROUND(AVG(v.total), 2)     AS "Ticket promedio (S/)",
             MAX(v.total)               AS "Venta mayor (S/)"
        FROM venta v
       WHERE v.estado = 'EMITIDA'
         AND (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
       GROUP BY TRUNC(v.fecha_venta)
       ORDER BY 1;
  END b07;

  -- B08 Ventas por mes con IGV (tabla VENTA)
  PROCEDURE b08 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT TO_CHAR(v.fecha_venta, 'YYYY-MM') AS "Mes",
             COUNT(*)                          AS "N.º de ventas",
             SUM(v.subtotal)                   AS "Subtotal (S/)",
             SUM(v.igv)                        AS "IGV 18% (S/)",
             SUM(v.total)                      AS "Total (S/)"
        FROM venta v
       WHERE v.estado = 'EMITIDA'
         AND (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
       GROUP BY TO_CHAR(v.fecha_venta, 'YYYY-MM')
       ORDER BY 1;
  END b08;

  -- B09 Medios de pago utilizados (tabla PAGO)
  PROCEDURE b09 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT pg.medio_pago                                              AS "Medio de pago",
             COUNT(*)                                                   AS "N.º de pagos",
             SUM(pg.monto_recibido - pg.vuelto)                         AS "Monto neto (S/)",
             ROUND(AVG(pg.monto_recibido - pg.vuelto), 2)               AS "Promedio (S/)",
             ROUND(RATIO_TO_REPORT(SUM(pg.monto_recibido - pg.vuelto)) OVER () * 100, 1) AS "% del total"
        FROM pago pg
       WHERE pg.estado = 'REGISTRADO'
         AND (p_desde IS NULL OR pg.fecha_pago >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR pg.fecha_pago <  TRUNC(p_hasta) + 1)
       GROUP BY pg.medio_pago
       ORDER BY 3 DESC;
  END b09;

  -- B10 Intentos de acceso al sistema por resultado (tabla ACCESO_LOG)
  PROCEDURE b10 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT a.resultado                   AS "Resultado",
             COUNT(*)                      AS "Intentos",
             COUNT(DISTINCT a.usuario)     AS "Usuarios distintos",
             MIN(a.fecha)                  AS "Primer registro",
             MAX(a.fecha)                  AS "Último registro"
        FROM acceso_log a
       WHERE (p_desde IS NULL OR a.fecha >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR a.fecha <  TRUNC(p_hasta) + 1)
       GROUP BY a.resultado
       ORDER BY 2 DESC;
  END b10;

END pkg_rep_basicos;
/

-- ---------------------------------------------------------------------
-- 5) PKG_REP_ESPECIFICOS: 10 reportes especificos (varias tablas y logica propia)
--    Solo administrador.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_rep_especificos AS
  PROCEDURE e01 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE e02 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE e03 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE e04 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE e05 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE e06 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE e07 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE e08 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE e09 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE e10 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
END pkg_rep_especificos;
/

CREATE OR REPLACE PACKAGE BODY pkg_rep_especificos AS

  -- E01 Vendedores que superaron sus propias ventas, ano por ano, en los ultimos 5 anos
  --     (ignora el rango de fechas: siempre mira el ano actual y los 4 anteriores)
  PROCEDURE e01 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    v_inicio DATE := ADD_MONTHS(TRUNC(pkg_rep_util.hoy, 'YYYY'), -48);
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      WITH anual AS (
        SELECT v.id_empleado,
               EXTRACT(YEAR FROM v.fecha_venta) AS anio,
               COUNT(*)                         AS num,
               SUM(v.total)                     AS total
          FROM venta v
         WHERE v.estado = 'EMITIDA'
           AND v.fecha_venta >= v_inicio
         GROUP BY v.id_empleado, EXTRACT(YEAR FROM v.fecha_venta)
      ),
      calc AS (
        SELECT a.id_empleado, a.anio, a.num, a.total,
               LAG(a.total) OVER (PARTITION BY a.id_empleado ORDER BY a.anio) AS anterior,
               MAX(a.total) OVER (PARTITION BY a.id_empleado ORDER BY a.anio
                                  ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS mejor_previo
          FROM anual a
      )
      SELECT INITCAP(e.nombres || ' ' || e.apellidos)                            AS "Vendedor",
             c.anio                                                              AS "Año",
             c.num                                                               AS "N.º de ventas",
             c.total                                                             AS "Ventas del año (S/)",
             c.anterior                                                          AS "Año anterior (S/)",
             ROUND((c.total - c.anterior) / NULLIF(c.anterior, 0) * 100, 1)      AS "Variación %",
             c.mejor_previo                                                      AS "Mejor año previo (S/)",
             CASE WHEN c.mejor_previo IS NULL THEN 'PRIMER AÑO'
                  WHEN c.total > c.mejor_previo THEN 'SUPERÓ SU RÉCORD'
                  ELSE 'NO SUPERÓ' END                                           AS "Resultado"
        FROM calc c
        JOIN empleado e ON e.id_empleado = c.id_empleado
       ORDER BY 1, 2;
  END e01;

  -- E02 Ranking de vendedores con participacion y ticket promedio
  PROCEDURE e02 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT RANK() OVER (ORDER BY SUM(v.total) DESC)                    AS "Puesto",
             INITCAP(e.nombres || ' ' || e.apellidos)                    AS "Vendedor",
             COUNT(*)                                                    AS "N.º de ventas",
             SUM(v.total)                                                AS "Total (S/)",
             ROUND(AVG(v.total), 2)                                      AS "Ticket promedio (S/)",
             ROUND(RATIO_TO_REPORT(SUM(v.total)) OVER () * 100, 1)       AS "% participación"
        FROM venta v
        JOIN empleado e ON e.id_empleado = v.id_empleado
       WHERE v.estado = 'EMITIDA'
         AND (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
       GROUP BY e.id_empleado, e.nombres, e.apellidos
       ORDER BY 1;
  END e02;

  -- E03 Los 20 productos mas vendidos (detalle + venta + producto + categoria)
  PROCEDURE e03 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT RANK() OVER (ORDER BY SUM(d.subtotal) DESC)  AS "Puesto",
             p.codigo                                     AS "Código",
             p.nombre                                     AS "Producto",
             c.nombre                                     AS "Categoría",
             SUM(d.cantidad)                              AS "Cantidad vendida",
             SUM(d.subtotal)                              AS "Monto (S/)"
        FROM detalle_venta d
        JOIN venta v     ON v.id_venta = d.id_venta
        JOIN producto p  ON p.id_producto = d.id_producto
        JOIN categoria c ON c.id_categoria = p.id_categoria
       WHERE v.estado = 'EMITIDA'
         AND (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
       GROUP BY p.id_producto, p.codigo, p.nombre, c.nombre
       ORDER BY 1, 3
       FETCH FIRST 20 ROWS ONLY;
  END e03;

  -- E04 Ventas por categoria con participacion
  PROCEDURE e04 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT c.nombre                                                        AS "Categoría",
             COUNT(DISTINCT v.id_venta)                                      AS "N.º de ventas",
             SUM(d.cantidad)                                                 AS "Unidades",
             SUM(d.subtotal)                                                 AS "Monto (S/)",
             ROUND(RATIO_TO_REPORT(SUM(d.subtotal)) OVER () * 100, 1)       AS "% de las ventas"
        FROM detalle_venta d
        JOIN venta v     ON v.id_venta = d.id_venta
        JOIN producto p  ON p.id_producto = d.id_producto
        JOIN categoria c ON c.id_categoria = p.id_categoria
       WHERE v.estado = 'EMITIDA'
         AND (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
       GROUP BY c.id_categoria, c.nombre
       ORDER BY 4 DESC;
  END e04;

  -- E05 Los 20 mejores clientes (venta + cliente)
  PROCEDURE e05 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT c.tipo_documento || ' ' || c.numero_documento  AS "Documento",
             INITCAP(c.nombre_razon_social)                 AS "Cliente",
             COUNT(*)                                       AS "Compras",
             SUM(v.total)                                   AS "Total (S/)",
             ROUND(AVG(v.total), 2)                         AS "Ticket promedio (S/)",
             MAX(v.fecha_venta)                             AS "Última compra"
        FROM venta v
        JOIN cliente c ON c.id_cliente = v.id_cliente
       WHERE v.estado = 'EMITIDA'
         AND (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
       GROUP BY c.id_cliente, c.tipo_documento, c.numero_documento, c.nombre_razon_social
       ORDER BY 4 DESC
       FETCH FIRST 20 ROWS ONLY;
  END e05;

  -- E06 Ventas de cada vendedor por medio de pago (venta + pago + empleado)
  PROCEDURE e06 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT INITCAP(e.nombres || ' ' || e.apellidos)                                   AS "Vendedor",
             SUM(CASE WHEN pg.medio_pago = 'EFECTIVO'      THEN v.total ELSE 0 END)     AS "Efectivo (S/)",
             SUM(CASE WHEN pg.medio_pago = 'TARJETA'       THEN v.total ELSE 0 END)     AS "Tarjeta (S/)",
             SUM(CASE WHEN pg.medio_pago = 'YAPE_PLIN'     THEN v.total ELSE 0 END)     AS "Yape/Plin (S/)",
             SUM(CASE WHEN pg.medio_pago = 'TRANSFERENCIA' THEN v.total ELSE 0 END)     AS "Transferencia (S/)",
             SUM(v.total)                                                               AS "Total (S/)"
        FROM venta v
        JOIN pago pg    ON pg.id_venta = v.id_venta
        JOIN empleado e ON e.id_empleado = v.id_empleado
       WHERE v.estado = 'EMITIDA'
         AND (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
       GROUP BY e.id_empleado, e.nombres, e.apellidos
       ORDER BY SUM(v.total) DESC;
  END e06;

  -- E07 Comprobantes emitidos por tipo y serie, con rango de numeracion
  PROCEDURE e07 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT cp.tipo                                                         AS "Tipo",
             cp.serie                                                        AS "Serie",
             COUNT(*)                                                        AS "Emitidos",
             MIN(cp.numero)                                                  AS "Desde N.º",
             MAX(cp.numero)                                                  AS "Hasta N.º",
             SUM(CASE WHEN cp.estado = 'ANULADO' THEN 1 ELSE 0 END)          AS "Anulados",
             SUM(CASE WHEN cp.estado = 'EMITIDO' THEN v.total ELSE 0 END)    AS "Monto vigente (S/)"
        FROM comprobante cp
        JOIN venta v ON v.id_venta = cp.id_venta
       WHERE (p_desde IS NULL OR cp.fecha_emision >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR cp.fecha_emision <  TRUNC(p_hasta) + 1)
       GROUP BY cp.tipo, cp.serie
       ORDER BY 1, 2;
  END e07;

  -- E08 Ventas anuladas con quien vendio, quien anulo y el motivo
  PROCEDURE e08 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT v.id_venta                                              AS "Venta N.º",
             cp.tipo || ' ' || cp.serie || '-' || LPAD(cp.numero, 8, '0') AS "Comprobante",
             v.fecha_venta                                           AS "Fecha de venta",
             INITCAP(cl.nombre_razon_social)                         AS "Cliente",
             INITCAP(ev.nombres || ' ' || ev.apellidos)              AS "Vendedor",
             v.total                                                 AS "Total (S/)",
             INITCAP(ea.nombres || ' ' || ea.apellidos)              AS "Anulada por",
             NVL(v.motivo_anulacion, '-')                            AS "Motivo"
        FROM venta v
        JOIN cliente cl       ON cl.id_cliente = v.id_cliente
        JOIN empleado ev      ON ev.id_empleado = v.id_empleado
        LEFT JOIN empleado ea ON ea.id_empleado = v.id_empleado_anula
        LEFT JOIN comprobante cp ON cp.id_venta = v.id_venta
       WHERE v.estado = 'ANULADA'
         AND (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
       ORDER BY v.fecha_venta;
  END e08;

  -- E09 Productos activos sin ventas en el periodo (stock inmovilizado)
  PROCEDURE e09 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT p.codigo                                  AS "Código",
             p.nombre                                  AS "Producto",
             c.nombre                                  AS "Categoría",
             p.stock_actual                            AS "Stock",
             p.precio_venta                            AS "Precio (S/)",
             ROUND(p.stock_actual * p.precio_venta, 2) AS "Valor en stock (S/)",
             (SELECT MAX(v2.fecha_venta)
                FROM detalle_venta d2
                JOIN venta v2 ON v2.id_venta = d2.id_venta
               WHERE d2.id_producto = p.id_producto
                 AND v2.estado = 'EMITIDA')            AS "Última venta"
        FROM producto p
        JOIN categoria c ON c.id_categoria = p.id_categoria
       WHERE p.estado = 'A'
         AND NOT EXISTS (SELECT 1
                           FROM detalle_venta d
                           JOIN venta v ON v.id_venta = d.id_venta
                          WHERE d.id_producto = p.id_producto
                            AND v.estado = 'EMITIDA'
                            AND (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1))
       ORDER BY 6 DESC, 2;
  END e09;

  -- E10 Cierres de caja por cajero y punto de venta
  PROCEDURE e10 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    OPEN p_cursor FOR
      SELECT cj.id_caja                                 AS "Caja N.º",
             pv.nombre                                  AS "Punto de venta",
             INITCAP(e.nombres || ' ' || e.apellidos)   AS "Cajero",
             cj.fecha_apertura                          AS "Apertura",
             cj.fecha_cierre                            AS "Cierre",
             cj.num_ventas                              AS "Ventas",
             cj.efectivo_esperado                       AS "Esperado (S/)",
             cj.efectivo_contado                        AS "Contado (S/)",
             cj.diferencia                              AS "Diferencia (S/)",
             cj.estado                                  AS "Estado"
        FROM caja cj
        JOIN empleado e     ON e.id_empleado = cj.id_empleado
        JOIN punto_venta pv ON pv.id_punto_venta = cj.id_punto_venta
       WHERE (p_desde IS NULL OR cj.fecha_apertura >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR cj.fecha_apertura <  TRUNC(p_hasta) + 1)
       ORDER BY cj.fecha_apertura DESC;
  END e10;

END pkg_rep_especificos;
/

-- ---------------------------------------------------------------------
-- 6) PKG_REP_COMPLEJOS: 10 reportes complejos hechos con programas PL/SQL
--    Cada uno arma su resultado paso a paso en la tabla temporal TMP_REP y al
--    final devuelve un cursor.  Solo administrador.
--    Controles usados: cursores explicitos y con parametros, FOR, WHILE, LOOP/EXIT,
--    IF/CASE, registros, colecciones (index-by, nested table, VARRAY), BULK COLLECT,
--    FORALL, SQL dinamico, excepciones propias y predefinidas, atributos de cursor.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_rep_complejos AS
  PROCEDURE k01 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE k02 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE k03 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE k04 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE k05 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE k06 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE k07 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE k08 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE k09 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE k10 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
END pkg_rep_complejos;
/

CREATE OR REPLACE PACKAGE BODY pkg_rep_complejos AS

  -- Funcion privada: arregla un rango de fechas (si faltan, toma los ultimos p_dias dias)
  PROCEDURE rango (p_desde IN DATE, p_hasta IN DATE, p_dias IN PLS_INTEGER, p_ini OUT DATE, p_fin OUT DATE) IS
    v_tmp DATE;
  BEGIN
    p_fin := TRUNC(NVL(p_hasta, pkg_rep_util.hoy));
    p_ini := TRUNC(NVL(p_desde, p_fin - (p_dias - 1)));
    IF p_fin < p_ini THEN
      v_tmp := p_ini;
      p_ini := p_fin;
      p_fin := v_tmp;
    END IF;
  END rango;

  -- ===================================================================
  -- K01 Clasificacion ABC (Pareto) de productos: cursor explicito con LOOP / FETCH / EXIT WHEN
  -- ===================================================================
  PROCEDURE k01 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    v_ini   DATE;
    v_fin   DATE;
    CURSOR c_prod IS
      SELECT p.codigo, p.nombre, SUM(d.cantidad) AS unidades, SUM(d.subtotal) AS monto
        FROM detalle_venta d
        JOIN venta v    ON v.id_venta = d.id_venta
        JOIN producto p ON p.id_producto = d.id_producto
       WHERE v.estado = 'EMITIDA'
         AND v.fecha_venta >= v_ini
         AND v.fecha_venta <  v_fin + 1
       GROUP BY p.id_producto, p.codigo, p.nombre
       ORDER BY monto DESC;
    r_prod  c_prod%ROWTYPE;
    v_total NUMBER;
    v_acum  NUMBER := 0;
    v_pct   NUMBER;
    v_orden PLS_INTEGER := 0;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    rango(p_desde, p_hasta, 30, v_ini, v_fin);

    SELECT NVL(SUM(d.subtotal), 0) INTO v_total
      FROM detalle_venta d
      JOIN venta v ON v.id_venta = d.id_venta
     WHERE v.estado = 'EMITIDA' AND v.fecha_venta >= v_ini AND v.fecha_venta < v_fin + 1;

    OPEN c_prod;
    LOOP
      FETCH c_prod INTO r_prod;
      EXIT WHEN c_prod%NOTFOUND;
      v_orden := v_orden + 1;
      v_acum  := v_acum + r_prod.monto;
      v_pct   := CASE WHEN v_total > 0 THEN ROUND(v_acum / v_total * 100, 2) ELSE 0 END;
      INSERT INTO tmp_rep (orden, t1, t2, t3, n1, n2, n3, n4)
      VALUES (v_orden, r_prod.codigo, r_prod.nombre, pkg_rep_util.clasificar_abc(v_pct),
              r_prod.unidades, r_prod.monto,
              ROUND(r_prod.monto / NULLIF(v_total, 0) * 100, 2), v_pct);
    END LOOP;
    CLOSE c_prod;

    OPEN p_cursor FOR
      SELECT orden AS "N.º", t1 AS "Código", t2 AS "Producto", t3 AS "Clase",
             n1 AS "Cantidad", n2 AS "Monto (S/)", n3 AS "% del total", n4 AS "% acumulado"
        FROM tmp_rep
       ORDER BY orden;
  END k01;

  -- ===================================================================
  -- K02 Sugerencia de reposicion de inventario: FOR con cursor, %ROWTYPE, ZERO_DIVIDE, CASE
  -- ===================================================================
  PROCEDURE k02 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    c_dias_hist CONSTANT PLS_INTEGER := 30;   -- dias de historial para el promedio
    c_dias_obj  CONSTANT PLS_INTEGER := 15;   -- dias de cobertura que se quiere tener
    v_hoy       DATE := pkg_rep_util.hoy;
    CURSOR c_prod IS
      SELECT p.id_producto, p.codigo, p.nombre, p.unidad_medida, p.stock_actual, p.stock_minimo
        FROM producto p
       WHERE p.estado = 'A'
       ORDER BY p.nombre;
    v_vendido NUMBER;
    v_prom    NUMBER;
    v_cob     NUMBER;
    v_sug     NUMBER;
    v_prior   VARCHAR2(10);
    v_pn      PLS_INTEGER;
    v_orden   PLS_INTEGER := 0;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    FOR r IN c_prod LOOP
      SELECT NVL(SUM(d.cantidad), 0) INTO v_vendido
        FROM detalle_venta d
        JOIN venta v ON v.id_venta = d.id_venta
       WHERE d.id_producto = r.id_producto
         AND v.estado = 'EMITIDA'
         AND v.fecha_venta >= v_hoy - c_dias_hist;
      v_prom := v_vendido / c_dias_hist;
      BEGIN
        v_cob := r.stock_actual / v_prom;          -- dias que alcanza el stock
      EXCEPTION
        WHEN ZERO_DIVIDE THEN
          v_cob := NULL;                           -- sin ventas recientes: no hay cobertura calculable
      END;
      v_sug := GREATEST(CEIL(v_prom * c_dias_obj + r.stock_minimo - r.stock_actual), 0);
      IF r.stock_actual = 0 THEN
        v_prior := 'URGENTE';  v_pn := 1;
      ELSIF r.stock_actual <= r.stock_minimo OR (v_cob IS NOT NULL AND v_cob < 7) THEN
        v_prior := 'ALTA';     v_pn := 2;
      ELSIF v_sug > 0 THEN
        v_prior := 'MEDIA';    v_pn := 3;
      ELSE
        v_prior := 'OK';       v_pn := 9;
      END IF;
      IF v_prior <> 'OK' THEN
        v_orden := v_orden + 1;
        INSERT INTO tmp_rep (orden, t1, t2, t3, t4, n1, n2, n3, n4, n5)
        VALUES (v_pn * 100000 + v_orden, r.codigo, r.nombre, r.unidad_medida, v_prior,
                r.stock_actual, r.stock_minimo, ROUND(v_prom, 2), ROUND(v_cob, 1), v_sug);
      END IF;
    END LOOP;

    OPEN p_cursor FOR
      SELECT t1 AS "Código", t2 AS "Producto", t3 AS "Unidad",
             n1 AS "Stock actual", n2 AS "Stock mínimo", n3 AS "Venta diaria (30 d)",
             n4 AS "Cobertura (días)", n5 AS "Reponer (sugerido)", t4 AS "Prioridad"
        FROM tmp_rep
       ORDER BY orden;
  END k02;

  -- ===================================================================
  -- K03 Flujo diario de ventas con acumulado y media movil de 7 dias:
  --     coleccion index-by + WHILE (incluye los dias sin ventas)
  -- ===================================================================
  PROCEDURE k03 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    TYPE t_num IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    v_tot   t_num;
    v_num   t_num;
    v_ini   DATE;
    v_fin   DATE;
    v_d     DATE;
    v_i     PLS_INTEGER;
    v_dia   NUMBER;
    v_nv    NUMBER;
    v_acum  NUMBER := 0;
    v_suma7 NUMBER;
    v_cnt   PLS_INTEGER;
    v_orden PLS_INTEGER := 0;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    rango(p_desde, p_hasta, 30, v_ini, v_fin);
    IF v_fin - v_ini > 399 THEN
      v_ini := v_fin - 399;                        -- maximo 400 dias por reporte
    END IF;

    FOR r IN (SELECT TRUNC(v.fecha_venta) AS dia, COUNT(*) AS n, SUM(v.total) AS total
                FROM venta v
               WHERE v.estado = 'EMITIDA'
                 AND v.fecha_venta >= v_ini
                 AND v.fecha_venta <  v_fin + 1
               GROUP BY TRUNC(v.fecha_venta)) LOOP
      v_tot(r.dia - v_ini) := r.total;
      v_num(r.dia - v_ini) := r.n;
    END LOOP;

    v_d := v_ini;
    WHILE v_d <= v_fin LOOP
      v_i := v_d - v_ini;
      IF v_tot.EXISTS(v_i) THEN
        v_dia := v_tot(v_i);
      ELSE
        v_dia := 0;
      END IF;
      IF v_num.EXISTS(v_i) THEN
        v_nv := v_num(v_i);
      ELSE
        v_nv := 0;
      END IF;
      v_acum  := v_acum + v_dia;
      v_suma7 := 0;
      v_cnt   := 0;
      FOR k IN GREATEST(v_i - 6, 0) .. v_i LOOP
        IF v_tot.EXISTS(k) THEN
          v_suma7 := v_suma7 + v_tot(k);
        END IF;
        v_cnt := v_cnt + 1;
      END LOOP;
      v_orden := v_orden + 1;
      INSERT INTO tmp_rep (orden, f1, t1, n1, n2, n3, n4)
      VALUES (v_orden, v_d, TO_CHAR(v_d, 'DY', 'NLS_DATE_LANGUAGE=SPANISH'),
              v_nv, v_dia, v_acum, ROUND(v_suma7 / v_cnt, 2));
      v_d := v_d + 1;
    END LOOP;

    OPEN p_cursor FOR
      SELECT f1 AS "Fecha", t1 AS "Día", n1 AS "N.º de ventas", n2 AS "Ventas del día (S/)",
             n3 AS "Acumulado (S/)", n4 AS "Media móvil 7 días (S/)"
        FROM tmp_rep
       ORDER BY orden;
  END k03;

  -- ===================================================================
  -- K04 Comisiones por tramos (escala referencial): registros + nested table + bucles anidados
  -- ===================================================================
  PROCEDURE k04 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    TYPE t_tramo  IS RECORD (desde NUMBER, hasta NUMBER, tasa NUMBER);
    TYPE t_tramos IS TABLE OF t_tramo;
    TYPE t_com    IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    v_tramos t_tramos := t_tramos();
    v_com    t_com;
    v_ini    DATE;
    v_fin    DATE;
    v_base   NUMBER;
    v_total_com NUMBER;
    v_c1     NUMBER;
    v_c2     NUMBER;
    v_c3     NUMBER;
    v_orden  PLS_INTEGER := 0;

    PROCEDURE agregar_tramo (p_desde_t IN NUMBER, p_hasta_t IN NUMBER, p_tasa IN NUMBER) IS
    BEGIN
      v_tramos.EXTEND;
      v_tramos(v_tramos.LAST).desde := p_desde_t;
      v_tramos(v_tramos.LAST).hasta := p_hasta_t;
      v_tramos(v_tramos.LAST).tasa  := p_tasa;
    END agregar_tramo;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    rango(p_desde, p_hasta, 30, v_ini, v_fin);

    -- Escala referencial: hasta 2,000 -> 1%;  de 2,000 a 5,000 -> 2%;  mas de 5,000 -> 3%
    agregar_tramo(0,     2000,   0.01);
    agregar_tramo(2000,  5000,   0.02);
    agregar_tramo(5000,  1E12,   0.03);

    FOR r IN (SELECT e.id_empleado,
                     INITCAP(e.nombres || ' ' || e.apellidos) AS nombre,
                     NVL(SUM(v.total), 0) AS total
                FROM empleado e
                LEFT JOIN venta v ON v.id_empleado = e.id_empleado
                                 AND v.estado = 'EMITIDA'
                                 AND v.fecha_venta >= v_ini
                                 AND v.fecha_venta <  v_fin + 1
               WHERE e.rol = 'VENDEDOR' AND e.estado = 'A'
               GROUP BY e.id_empleado, e.nombres, e.apellidos
               ORDER BY 3 DESC) LOOP
      v_total_com := 0;
      FOR i IN 1 .. v_tramos.COUNT LOOP
        v_base := GREATEST(LEAST(r.total, v_tramos(i).hasta) - v_tramos(i).desde, 0);
        v_com(i) := ROUND(v_base * v_tramos(i).tasa, 2);
        v_total_com := v_total_com + v_com(i);
      END LOOP;
      v_orden := v_orden + 1;
      v_c1 := v_com(1);
      v_c2 := v_com(2);
      v_c3 := v_com(3);
      INSERT INTO tmp_rep (orden, t1, n1, n2, n3, n4, n5, n6)
      VALUES (v_orden, r.nombre, r.total, v_c1, v_c2, v_c3, v_total_com,
              ROUND(v_total_com / NULLIF(r.total, 0) * 100, 2));
    END LOOP;

    OPEN p_cursor FOR
      SELECT t1 AS "Vendedor", n1 AS "Ventas (S/)", n2 AS "Tramo 1 – 1% (S/)",
             n3 AS "Tramo 2 – 2% (S/)", n4 AS "Tramo 3 – 3% (S/)",
             n5 AS "Comisión total (S/)", n6 AS "% efectivo"
        FROM tmp_rep
       ORDER BY orden;
  END k04;

  -- ===================================================================
  -- K05 Cuadre de cajas con semaforo: excepcion propia (RAISE / WHEN) dentro de un FOR
  -- ===================================================================
  PROCEDURE k05 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    e_inconsistente EXCEPTION;
    v_ini     DATE;
    v_fin     DATE;
    v_esp     NUMBER;
    v_dif     NUMBER;
    v_estado  VARCHAR2(20);
    v_sem     VARCHAR2(10);
    v_orden   PLS_INTEGER := 0;
    v_cajas   PLS_INTEGER := 0;
    v_incons  PLS_INTEGER := 0;
    v_faltante NUMBER := 0;
    v_sobrante NUMBER := 0;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    rango(p_desde, p_hasta, 30, v_ini, v_fin);

    FOR r IN (SELECT cj.id_caja, cj.fecha_apertura, pv.nombre AS pv,
                     INITCAP(e.nombres || ' ' || e.apellidos) AS cajero,
                     cj.monto_inicial, cj.total_efectivo, cj.efectivo_esperado,
                     cj.efectivo_contado, NVL(cj.diferencia, 0) AS diferencia
                FROM caja cj
                JOIN empleado e     ON e.id_empleado = cj.id_empleado
                JOIN punto_venta pv ON pv.id_punto_venta = cj.id_punto_venta
               WHERE cj.estado = 'CERRADA'
                 AND cj.fecha_apertura >= v_ini
                 AND cj.fecha_apertura <  v_fin + 1
               ORDER BY cj.fecha_apertura) LOOP
      v_cajas := v_cajas + 1;
      BEGIN
        -- Se recalcula lo que debio haber y se compara con lo guardado al cerrar la caja
        v_esp := r.monto_inicial + NVL(r.total_efectivo, 0);
        v_dif := r.efectivo_contado - r.efectivo_esperado;
        IF ABS(v_esp - r.efectivo_esperado) > 0.01 OR ABS(v_dif - NVL(r.diferencia, 0)) > 0.01 THEN
          RAISE e_inconsistente;
        END IF;
        v_estado := CASE WHEN r.diferencia = 0 THEN 'CUADRA'
                         WHEN r.diferencia > 0 THEN 'SOBRANTE'
                         ELSE 'FALTANTE' END;
        v_sem := pkg_rep_util.semaforo(ABS(r.diferencia), 0.01, 5.01);
        IF r.diferencia < 0 THEN
          v_faltante := v_faltante + r.diferencia;
        ELSE
          v_sobrante := v_sobrante + r.diferencia;
        END IF;
      EXCEPTION
        WHEN e_inconsistente THEN
          v_estado := 'INCONSISTENTE';
          v_sem    := 'ROJO';
          v_incons := v_incons + 1;
      END;
      v_orden := v_orden + 1;
      INSERT INTO tmp_rep (orden, f1, t1, t2, t3, t4, n1, n2, n3, n4)
      VALUES (v_orden, TRUNC(r.fecha_apertura), 'N.º ' || r.id_caja, r.pv, r.cajero, v_estado,
              r.efectivo_esperado, r.efectivo_contado, r.diferencia, NULL);
      UPDATE tmp_rep SET n4 = DECODE(v_sem, 'VERDE', 0, 'AMARILLO', 1, 2) WHERE orden = v_orden;
    END LOOP;

    -- Fila de resumen al final
    v_orden := v_orden + 1;
    INSERT INTO tmp_rep (orden, t1, t2, t3, t4, n1, n2, n3, n4)
    VALUES (v_orden, 'RESUMEN', v_cajas || ' cajas', v_incons || ' inconsistentes', 'TOTAL',
            v_sobrante, v_faltante, v_sobrante + v_faltante, NULL);

    OPEN p_cursor FOR
      SELECT f1 AS "Fecha", t1 AS "Caja", t2 AS "Punto de venta", t3 AS "Cajero", t4 AS "Resultado",
             n1 AS "Esperado / Sobrantes (S/)", n2 AS "Contado / Faltantes (S/)",
             n3 AS "Diferencia (S/)",
             CASE n4 WHEN 0 THEN 'VERDE' WHEN 1 THEN 'AMARILLO' WHEN 2 THEN 'ROJO' ELSE '' END AS "Semáforo"
        FROM tmp_rep
       ORDER BY orden;
  END k05;

  -- ===================================================================
  -- K06 Rotacion de inventario por categoria: SQL dinamico (EXECUTE IMMEDIATE ... USING)
  -- ===================================================================
  PROCEDURE k06 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    v_ini    DATE;
    v_fin    DATE;
    v_dias   NUMBER;
    v_sql    VARCHAR2(1000);
    v_unid   NUMBER;
    v_monto  NUMBER;
    v_stock  NUMBER;
    v_nprod  NUMBER;
    v_rot    NUMBER;
    v_cob    NUMBER;
    v_nivel  VARCHAR2(10);
    v_orden  PLS_INTEGER := 0;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    rango(p_desde, p_hasta, 30, v_ini, v_fin);
    v_dias := v_fin - v_ini + 1;
    v_sql := 'SELECT NVL(SUM(d.cantidad), 0), NVL(SUM(d.subtotal), 0) '
          || 'FROM detalle_venta d '
          || 'JOIN venta v ON v.id_venta = d.id_venta '
          || 'JOIN producto p ON p.id_producto = d.id_producto '
          || 'WHERE p.id_categoria = :1 AND v.estado = ''EMITIDA'' '
          || 'AND v.fecha_venta >= :2 AND v.fecha_venta < :3';

    FOR cat IN (SELECT id_categoria, nombre FROM categoria WHERE estado = 'A' ORDER BY nombre) LOOP
      EXECUTE IMMEDIATE v_sql INTO v_unid, v_monto USING cat.id_categoria, v_ini, v_fin + 1;
      SELECT NVL(SUM(stock_actual), 0), COUNT(*) INTO v_stock, v_nprod
        FROM producto
       WHERE id_categoria = cat.id_categoria AND estado = 'A';
      v_rot := CASE WHEN v_stock > 0 THEN ROUND(v_unid / v_stock, 2) ELSE NULL END;
      IF v_unid > 0 THEN
        v_cob := ROUND(v_stock / (v_unid / v_dias), 1);
      ELSE
        v_cob := NULL;
      END IF;
      v_nivel := CASE WHEN v_rot IS NULL THEN 'SIN STOCK'
                      WHEN v_rot >= 1   THEN 'ALTA'
                      WHEN v_rot >= 0.3 THEN 'MEDIA'
                      ELSE 'BAJA' END;
      v_orden := v_orden + 1;
      INSERT INTO tmp_rep (orden, t1, t2, n1, n2, n3, n4, n5, n6)
      VALUES (v_orden, cat.nombre, v_nivel, v_nprod, v_unid, v_monto, v_stock, v_rot, v_cob);
    END LOOP;

    OPEN p_cursor FOR
      SELECT t1 AS "Categoría", n1 AS "Productos", n2 AS "Unidades vendidas", n3 AS "Monto vendido (S/)",
             n4 AS "Stock actual", n5 AS "Rotación (vendido / stock)", n6 AS "Cobertura (días)", t2 AS "Rotación"
        FROM tmp_rep
       ORDER BY orden;
  END k06;

  -- ===================================================================
  -- K07 Segmentacion de clientes (recencia, frecuencia, monto):
  --     BULK COLLECT ... LIMIT con registros, y FORALL para guardar el resultado
  -- ===================================================================
  PROCEDURE k07 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    TYPE t_cli IS RECORD (nombre VARCHAR2(150), recencia NUMBER, frecuencia NUMBER, monto NUMBER);
    TYPE t_cli_tab IS TABLE OF t_cli;
    TYPE t_out_tab IS TABLE OF tmp_rep%ROWTYPE INDEX BY PLS_INTEGER;
    v_tab    t_cli_tab;
    v_out    t_out_tab;
    v_ini    DATE;
    v_fin    DATE;
    v_prom_f NUMBER;
    v_prom_m NUMBER;
    v_seg    VARCHAR2(15);
    v_orden  PLS_INTEGER := 0;
    CURSOR c_cli IS
      SELECT INITCAP(c.nombre_razon_social),
             v_fin - TRUNC(MAX(v.fecha_venta)),
             COUNT(*),
             SUM(v.total)
        FROM venta v
        JOIN cliente c ON c.id_cliente = v.id_cliente
       WHERE v.estado = 'EMITIDA'
         AND v.fecha_venta >= v_ini
         AND v.fecha_venta <  v_fin + 1
       GROUP BY c.id_cliente, c.nombre_razon_social;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    rango(p_desde, p_hasta, 90, v_ini, v_fin);

    -- Primero los promedios (para comparar a cada cliente contra el promedio)
    SELECT NVL(AVG(x.frec), 0), NVL(AVG(x.monto), 0) INTO v_prom_f, v_prom_m
      FROM (SELECT COUNT(*) AS frec, SUM(v.total) AS monto
              FROM venta v
             WHERE v.estado = 'EMITIDA' AND v.fecha_venta >= v_ini AND v.fecha_venta < v_fin + 1
             GROUP BY v.id_cliente) x;

    OPEN c_cli;
    LOOP
      FETCH c_cli BULK COLLECT INTO v_tab LIMIT 100;
      EXIT WHEN v_tab.COUNT = 0;
      v_out.DELETE;
      FOR i IN 1 .. v_tab.COUNT LOOP
        v_seg := CASE
                   WHEN v_tab(i).recencia <= 30 AND v_tab(i).frecuencia >= v_prom_f
                        AND v_tab(i).monto >= v_prom_m THEN 'CAMPEÓN'
                   WHEN v_tab(i).recencia <= 30 THEN 'ACTIVO'
                   WHEN v_tab(i).recencia <= 60 THEN 'EN RIESGO'
                   ELSE 'DORMIDO'
                 END;
        v_orden := v_orden + 1;
        v_out(i).orden := v_orden;
        v_out(i).t1    := v_tab(i).nombre;
        v_out(i).t2    := v_seg;
        v_out(i).n1    := v_tab(i).recencia;
        v_out(i).n2    := v_tab(i).frecuencia;
        v_out(i).n3    := v_tab(i).monto;
      END LOOP;
      FORALL j IN 1 .. v_out.COUNT
        INSERT INTO tmp_rep VALUES v_out(j);
    END LOOP;
    CLOSE c_cli;

    OPEN p_cursor FOR
      SELECT t1 AS "Cliente", t2 AS "Segmento", n1 AS "Días desde su última compra",
             n2 AS "N.º de compras", n3 AS "Monto comprado (S/)"
        FROM tmp_rep
       ORDER BY n3 DESC;
  END k07;

  -- ===================================================================
  -- K08 Tendencia y proyeccion de ventas (regresion lineal por minimos cuadrados):
  --     VARRAY de 12 meses y calculo matematico
  -- ===================================================================
  PROCEDURE k08 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    TYPE t_meses IS VARRAY(12) OF NUMBER;
    v_y     t_meses := t_meses();
    v_fin_mes DATE;
    v_mes   DATE;
    v_x     NUMBER;
    v_sx    NUMBER := 0;
    v_sy    NUMBER := 0;
    v_sxy   NUMBER := 0;
    v_sxx   NUMBER := 0;
    v_a     NUMBER;
    v_b     NUMBER;
    v_ant   NUMBER;
    v_tend  NUMBER;
    v_var   NUMBER;
    v_real  NUMBER;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    -- Termina en el mes de "Hasta" (o el mes actual) y mira 12 meses hacia atras
    v_fin_mes := TRUNC(NVL(p_hasta, pkg_rep_util.hoy), 'MM');

    FOR i IN 1 .. 12 LOOP
      v_mes := ADD_MONTHS(v_fin_mes, i - 12);
      SELECT NVL(SUM(v.total), 0) INTO v_x
        FROM venta v
       WHERE v.estado = 'EMITIDA'
         AND v.fecha_venta >= v_mes
         AND v.fecha_venta <  ADD_MONTHS(v_mes, 1);
      v_y.EXTEND;
      v_y(i) := v_x;
      v_sx  := v_sx + i;
      v_sy  := v_sy + v_x;
      v_sxy := v_sxy + i * v_x;
      v_sxx := v_sxx + i * i;
    END LOOP;

    v_b := (12 * v_sxy - v_sx * v_sy) / (12 * v_sxx - v_sx * v_sx);   -- pendiente
    v_a := (v_sy - v_b * v_sx) / 12;                                    -- intercepto

    FOR i IN 1 .. 15 LOOP
      v_mes  := ADD_MONTHS(v_fin_mes, i - 12);
      v_tend := ROUND(GREATEST(v_a + v_b * i, 0), 2);
      IF i <= 12 THEN
        v_real := v_y(i);
        IF v_ant IS NULL OR v_ant = 0 THEN
          v_var := NULL;
        ELSE
          v_var := ROUND((v_real - v_ant) / v_ant * 100, 1);
        END IF;
        INSERT INTO tmp_rep (orden, t1, t2, n1, n2, n3)
        VALUES (i, TO_CHAR(v_mes, 'YYYY-MM'), 'REAL', v_real, v_tend, v_var);
        v_ant := v_real;
      ELSE
        INSERT INTO tmp_rep (orden, t1, t2, n1, n2, n3)
        VALUES (i, TO_CHAR(v_mes, 'YYYY-MM'), 'PROYECCIÓN', NULL, v_tend, NULL);
      END IF;
    END LOOP;

    OPEN p_cursor FOR
      SELECT t1 AS "Mes", t2 AS "Tipo", n1 AS "Ventas reales (S/)", n2 AS "Línea de tendencia (S/)",
             n3 AS "Variación vs mes anterior %"
        FROM tmp_rep
       ORDER BY orden;
  END k08;

  -- ===================================================================
  -- K09 Kardex valorizado: cursores anidados, el interno con parametro
  -- ===================================================================
  PROCEDURE k09 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    c_max CONSTANT PLS_INTEGER := 1500;
    v_ini   DATE;
    v_fin   DATE;
    v_saldo NUMBER;
    v_orden PLS_INTEGER := 0;
    v_trunc BOOLEAN := FALSE;
    CURSOR c_prod IS
      SELECT p.id_producto, p.codigo, p.nombre, p.precio_venta
        FROM producto p
       WHERE p.estado = 'A'
         AND EXISTS (SELECT 1 FROM movimiento_stock m
                      WHERE m.id_producto = p.id_producto
                        AND m.fecha_mov >= v_ini AND m.fecha_mov < v_fin + 1)
       ORDER BY p.nombre;
    CURSOR c_mov (p_id IN NUMBER) IS
      SELECT m.fecha_mov, m.tipo, m.cantidad
        FROM movimiento_stock m
       WHERE m.id_producto = p_id
         AND m.fecha_mov >= v_ini AND m.fecha_mov < v_fin + 1
       ORDER BY m.fecha_mov, m.id_movimiento;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    rango(p_desde, p_hasta, 30, v_ini, v_fin);

    FOR p IN c_prod LOOP
      EXIT WHEN v_trunc;
      SELECT NVL(SUM(cantidad), 0) INTO v_saldo
        FROM movimiento_stock
       WHERE id_producto = p.id_producto AND fecha_mov < v_ini;
      v_orden := v_orden + 1;
      INSERT INTO tmp_rep (orden, t1, t2, t3, n1, n2, n3, n4)
      VALUES (v_orden, p.codigo || ' - ' || p.nombre, 'SALDO INICIAL', NULL, NULL, v_saldo,
              ROUND(v_saldo * p.precio_venta, 2), p.precio_venta);
      FOR m IN c_mov(p.id_producto) LOOP
        v_saldo := v_saldo + m.cantidad;
        v_orden := v_orden + 1;
        INSERT INTO tmp_rep (orden, f1, t1, t2, n1, n2, n3, n4)
        VALUES (v_orden, TRUNC(m.fecha_mov), p.codigo || ' - ' || p.nombre, m.tipo, m.cantidad, v_saldo,
                ROUND(v_saldo * p.precio_venta, 2), p.precio_venta);
        IF v_orden >= c_max THEN
          v_trunc := TRUE;
          EXIT;
        END IF;
      END LOOP;
    END LOOP;
    IF v_trunc THEN
      INSERT INTO tmp_rep (orden, t1, t2) VALUES (v_orden + 1, 'LISTADO LIMITADO A ' || c_max || ' FILAS', 'REDUZCA EL RANGO DE FECHAS');
    END IF;

    OPEN p_cursor FOR
      SELECT t1 AS "Producto", f1 AS "Fecha", t2 AS "Movimiento", n1 AS "Cantidad",
             n2 AS "Saldo (según movimientos)", n4 AS "Precio venta (S/)", n3 AS "Valor del saldo (S/)"
        FROM tmp_rep
       ORDER BY orden;
  END k09;

  -- ===================================================================
  -- K10 Conciliacion de ventas: funciones privadas, atributo SQL%ROWCOUNT y RAISE
  -- ===================================================================
  FUNCTION suma_detalle (p_id_venta IN NUMBER) RETURN NUMBER IS
    v_suma NUMBER;
  BEGIN
    SELECT NVL(SUM(subtotal), 0) INTO v_suma FROM detalle_venta WHERE id_venta = p_id_venta;
    RETURN v_suma;
  END suma_detalle;

  FUNCTION pago_neto (p_id_venta IN NUMBER, p_cuantos OUT NUMBER) RETURN NUMBER IS
    v_neto NUMBER;
  BEGIN
    SELECT NVL(SUM(monto_recibido - vuelto), 0), COUNT(*) INTO v_neto, p_cuantos
      FROM pago
     WHERE id_venta = p_id_venta AND estado = 'REGISTRADO';
    RETURN v_neto;
  END pago_neto;

  PROCEDURE k10 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    v_ini     DATE;
    v_fin     DATE;
    v_sd      NUMBER;
    v_neto    NUMBER;
    v_pagos   NUMBER;
    v_comp    NUMBER;
    v_obs     VARCHAR2(400);
    v_rev     PLS_INTEGER := 0;
    v_bad     PLS_INTEGER := 0;
    v_sin_cp  PLS_INTEGER := 0;
    v_orden   PLS_INTEGER := 0;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    rango(p_desde, p_hasta, 30, v_ini, v_fin);

    -- Ventas emitidas que no tienen comprobante (una sola sentencia; SQL%ROWCOUNT dice cuantas)
    INSERT INTO tmp_rep (orden, t1, t2, t3, n1)
    SELECT 100000 + v.id_venta, 'Venta N.º ' || v.id_venta, 'Sin comprobante', 'No existe comprobante para la venta', v.total
      FROM venta v
     WHERE v.estado = 'EMITIDA'
       AND v.fecha_venta >= v_ini AND v.fecha_venta < v_fin + 1
       AND NOT EXISTS (SELECT 1 FROM comprobante cp WHERE cp.id_venta = v.id_venta);
    v_sin_cp := SQL%ROWCOUNT;

    FOR r IN (SELECT v.id_venta, v.fecha_venta, v.subtotal, v.igv, v.total
                FROM venta v
               WHERE v.estado = 'EMITIDA'
                 AND v.fecha_venta >= v_ini AND v.fecha_venta < v_fin + 1
               ORDER BY v.id_venta) LOOP
      v_rev := v_rev + 1;
      v_obs := NULL;
      v_sd   := suma_detalle(r.id_venta);
      v_neto := pago_neto(r.id_venta, v_pagos);
      IF ABS(v_sd - r.subtotal) > 0.05 AND ABS(v_sd - r.total) > 0.05 THEN
        v_obs := v_obs || 'Detalle (' || v_sd || ') no coincide con la venta. ';
      END IF;
      IF ABS(r.subtotal + r.igv - r.total) > 0.01 THEN
        v_obs := v_obs || 'Subtotal + IGV no suma el total. ';
      END IF;
      IF v_pagos <> 1 THEN
        v_obs := v_obs || 'Pagos registrados: ' || v_pagos || '. ';
      ELSIF ABS(v_neto - r.total) > 0.01 THEN
        v_obs := v_obs || 'Pago neto (' || v_neto || ') distinto del total. ';
      END IF;
      IF v_obs IS NOT NULL THEN
        v_bad := v_bad + 1;
        INSERT INTO tmp_rep (orden, f1, t1, t2, t3, n1, n2)
        VALUES (200000 + v_bad, TRUNC(r.fecha_venta), 'Venta N.º ' || r.id_venta, 'Inconsistente',
                SUBSTR(v_obs, 1, 200), r.total, v_sd);
      END IF;
    END LOOP;

    -- Resumen al inicio
    INSERT INTO tmp_rep (orden, t1, t2, t3, n1, n2)
    VALUES (0, 'RESUMEN', CASE WHEN v_bad + v_sin_cp = 0 THEN 'TODO CONCILIADO' ELSE 'REVISAR' END,
            'Ventas revisadas: ' || v_rev || ' · con diferencias: ' || v_bad || ' · sin comprobante: ' || v_sin_cp,
            v_rev, v_bad + v_sin_cp);

    OPEN p_cursor FOR
      SELECT t1 AS "Referencia", f1 AS "Fecha", t2 AS "Resultado", t3 AS "Observación",
             n1 AS "Total venta / Revisadas", n2 AS "Suma del detalle / Con problemas"
        FROM tmp_rep
       ORDER BY orden;
  END k10;

END pkg_rep_complejos;
/

-- ---------------------------------------------------------------------
-- 7) PKG_REP_CONTROL: 5 reportes de control
--    Nacen de los disparadores: cada trigger deja su huella en una tabla CTRL_*;
--    el reporte la lee con un procedimiento, usa la tabla temporal TMP_REP
--    y funciones de PKG_REP_UTIL.  Solo administrador.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_rep_control AS
  PROCEDURE c01 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE c02 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE c03 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE c04 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE c05 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
END pkg_rep_control;
/

CREATE OR REPLACE PACKAGE BODY pkg_rep_control AS

  -- Porcentaje seguro (evita dividir entre cero)
  FUNCTION pct (p_parte IN NUMBER, p_total IN NUMBER) RETURN NUMBER IS
  BEGIN
    IF p_total IS NULL OR p_total = 0 THEN
      RETURN NULL;
    END IF;
    RETURN ROUND(p_parte / p_total * 100, 1);
  END pct;

  -- ===================================================================
  -- C01 Cambios de precio (trigger TRG_CTRL_PRECIO)
  -- ===================================================================
  PROCEDURE c01 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    v_var   NUMBER;
    v_orden PLS_INTEGER := 0;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    FOR r IN (SELECT c.fecha, p.codigo, p.nombre, c.precio_anterior, c.precio_nuevo,
                     (SELECT MAX(e.usuario)
                        FROM auditoria a
                        JOIN empleado e ON e.id_empleado = a.id_empleado
                       WHERE a.tabla = 'PRODUCTO'
                         AND a.campo = 'precio_venta'
                         AND a.id_registro = c.id_producto
                         AND a.fecha BETWEEN c.fecha - INTERVAL '5' SECOND
                                         AND c.fecha + INTERVAL '5' SECOND) AS responsable
                FROM ctrl_cambio_precio c
                JOIN producto p ON p.id_producto = c.id_producto
               WHERE (p_desde IS NULL OR c.fecha >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR c.fecha <  TRUNC(p_hasta) + 1)
               ORDER BY c.fecha DESC) LOOP
      v_var   := pct(r.precio_nuevo - r.precio_anterior, r.precio_anterior);
      v_orden := v_orden + 1;
      INSERT INTO tmp_rep (orden, f1, t1, t2, t3, t4, n1, n2, n3)
      VALUES (v_orden, TRUNC(r.fecha), r.codigo, r.nombre, pkg_rep_util.nivel_variacion(v_var),
              NVL(r.responsable, '-'), r.precio_anterior, r.precio_nuevo, v_var);
    END LOOP;
    OPEN p_cursor FOR
      SELECT f1 AS "Fecha", t1 AS "Código", t2 AS "Producto", n1 AS "Precio anterior (S/)",
             n2 AS "Precio nuevo (S/)", n3 AS "Variación %", t3 AS "Nivel", t4 AS "Registrado por"
        FROM tmp_rep
       ORDER BY orden;
  END c01;

  -- ===================================================================
  -- C02 Anulaciones por vendedor (trigger TRG_CTRL_ANULACION)
  -- ===================================================================
  PROCEDURE c02 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    v_vendido NUMBER;
    v_pct_n   NUMBER;
    v_nivel   VARCHAR2(10);
    v_orden   PLS_INTEGER := 0;
    v_tot_n   NUMBER := 0;
    v_tot_m   NUMBER := 0;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    FOR r IN (SELECT a.id_vendedor,
                     INITCAP(e.nombres || ' ' || e.apellidos) AS vendedor,
                     COUNT(*)                                 AS anuladas,
                     SUM(a.total)                             AS monto,
                     ROUND(AVG(a.minutos), 1)                 AS minutos_prom,
                     SUM(CASE WHEN a.minutos <= 5 THEN 1 ELSE 0 END) AS rapidas
                FROM ctrl_anulacion a
                JOIN empleado e ON e.id_empleado = a.id_vendedor
               WHERE (p_desde IS NULL OR a.fecha >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR a.fecha <  TRUNC(p_hasta) + 1)
               GROUP BY a.id_vendedor, e.nombres, e.apellidos
               ORDER BY 3 DESC) LOOP
      SELECT COUNT(*) INTO v_vendido
        FROM venta v
       WHERE v.id_empleado = r.id_vendedor
         AND (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1);
      v_pct_n := pct(r.anuladas, v_vendido);
      v_nivel := pkg_rep_util.semaforo(NVL(v_pct_n, 0), 3, 6);
      v_tot_n := v_tot_n + r.anuladas;
      v_tot_m := v_tot_m + r.monto;
      v_orden := v_orden + 1;
      INSERT INTO tmp_rep (orden, t1, t2, n1, n2, n3, n4, n5, n6)
      VALUES (v_orden, r.vendedor, v_nivel, r.anuladas, r.monto, v_vendido, v_pct_n, r.minutos_prom, r.rapidas);
    END LOOP;
    IF v_orden > 0 THEN
      INSERT INTO tmp_rep (orden, t1, t2, n1, n2)
      VALUES (v_orden + 1, 'TOTAL', NULL, v_tot_n, v_tot_m);
    END IF;
    OPEN p_cursor FOR
      SELECT t1 AS "Vendedor", n1 AS "Ventas anuladas", n2 AS "Monto anulado (S/)",
             n3 AS "Ventas registradas", n4 AS "% anulado", n5 AS "Minutos promedio hasta anular",
             n6 AS "Anuladas en 5 min o menos", t2 AS "Semáforo"
        FROM tmp_rep
       ORDER BY orden;
  END c02;

  -- ===================================================================
  -- C03 Productos que cayeron a stock critico (trigger TRG_CTRL_STOCK_CRITICO)
  -- ===================================================================
  PROCEDURE c03 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    v_hoy    DATE := pkg_rep_util.hoy;
    v_dias   NUMBER;
    v_nivel  VARCHAR2(10);
    v_orden  PLS_INTEGER := 0;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    FOR r IN (SELECT p.codigo, p.nombre, p.stock_actual, p.stock_minimo,
                     COUNT(*)            AS veces,
                     MIN(s.stock_resultante) AS peor_stock,
                     MAX(s.fecha)        AS ultimo
                FROM ctrl_stock_critico s
                JOIN producto p ON p.id_producto = s.id_producto
               WHERE (p_desde IS NULL OR s.fecha >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR s.fecha <  TRUNC(p_hasta) + 1)
               GROUP BY p.id_producto, p.codigo, p.nombre, p.stock_actual, p.stock_minimo
               ORDER BY 5 DESC, 7 DESC) LOOP
      v_dias  := v_hoy - TRUNC(r.ultimo);
      v_nivel := pkg_rep_util.semaforo(r.veces, 3, 6);
      v_orden := v_orden + 1;
      INSERT INTO tmp_rep (orden, t1, t2, t3, f1, n1, n2, n3, n4, n5)
      VALUES (v_orden, r.codigo, r.nombre, v_nivel, TRUNC(r.ultimo), r.veces, r.peor_stock,
              r.stock_minimo, r.stock_actual, v_dias);
    END LOOP;
    OPEN p_cursor FOR
      SELECT t1 AS "Código", t2 AS "Producto", n1 AS "Veces en nivel crítico", n2 AS "Peor stock registrado",
             n3 AS "Stock mínimo", n4 AS "Stock actual", f1 AS "Último evento",
             n5 AS "Días desde el último evento", t3 AS "Semáforo"
        FROM tmp_rep
       ORDER BY orden;
  END c03;

  -- ===================================================================
  -- C04 Diferencias de caja por cajero (trigger TRG_CTRL_CAJA_DIFERENCIA)
  -- ===================================================================
  PROCEDURE c04 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    v_nivel  VARCHAR2(10);
    v_orden  PLS_INTEGER := 0;
    v_tot_f  NUMBER := 0;
    v_tot_s  NUMBER := 0;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    FOR r IN (SELECT INITCAP(e.nombres || ' ' || e.apellidos) AS cajero,
                     COUNT(*)                                          AS eventos,
                     SUM(CASE WHEN d.diferencia < 0 THEN d.diferencia ELSE 0 END) AS faltantes,
                     SUM(CASE WHEN d.diferencia > 0 THEN d.diferencia ELSE 0 END) AS sobrantes,
                     SUM(d.diferencia)                                 AS neto,
                     MAX(ABS(d.diferencia))                            AS mayor
                FROM ctrl_caja_diferencia d
                JOIN empleado e ON e.id_empleado = d.id_empleado
               WHERE (p_desde IS NULL OR d.fecha >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR d.fecha <  TRUNC(p_hasta) + 1)
               GROUP BY e.id_empleado, e.nombres, e.apellidos
               ORDER BY 6 DESC) LOOP
      v_nivel := pkg_rep_util.semaforo(r.mayor, 5, 20);
      v_tot_f := v_tot_f + r.faltantes;
      v_tot_s := v_tot_s + r.sobrantes;
      v_orden := v_orden + 1;
      INSERT INTO tmp_rep (orden, t1, t2, n1, n2, n3, n4, n5)
      VALUES (v_orden, r.cajero, v_nivel, r.eventos, r.faltantes, r.sobrantes, r.neto, r.mayor);
    END LOOP;
    IF v_orden > 0 THEN
      INSERT INTO tmp_rep (orden, t1, t2, n2, n3, n4)
      VALUES (v_orden + 1, 'TOTAL', NULL, v_tot_f, v_tot_s, v_tot_f + v_tot_s);
    END IF;
    OPEN p_cursor FOR
      SELECT t1 AS "Cajero", n1 AS "Cajas con diferencia", n2 AS "Faltantes (S/)", n3 AS "Sobrantes (S/)",
             n4 AS "Neto (S/)", n5 AS "Mayor diferencia (S/)", t2 AS "Semáforo"
        FROM tmp_rep
       ORDER BY orden;
  END c04;

  -- ===================================================================
  -- C05 Ventas de monto atipico (trigger TRG_CTRL_VENTA_ATIPICA)
  -- ===================================================================
  PROCEDURE c05 (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
    v_prom   NUMBER;
    v_veces  NUMBER;
    v_orden  PLS_INTEGER := 0;
  BEGIN
    pkg_rep_util.validar(p_id_empleado, TRUE);
    DELETE FROM tmp_rep;
    SELECT NVL(AVG(total), 0) INTO v_prom FROM venta WHERE estado = 'EMITIDA';
    FOR r IN (SELECT a.fecha, a.id_venta,
                     INITCAP(e.nombres || ' ' || e.apellidos) AS vendedor,
                     INITCAP(c.nombre_razon_social)           AS cliente,
                     a.total, a.umbral
                FROM ctrl_venta_atipica a
                JOIN empleado e ON e.id_empleado = a.id_empleado
                JOIN cliente c  ON c.id_cliente = a.id_cliente
               WHERE (p_desde IS NULL OR a.fecha >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR a.fecha <  TRUNC(p_hasta) + 1)
               ORDER BY a.total DESC) LOOP
      v_veces := CASE WHEN v_prom > 0 THEN ROUND(r.total / v_prom, 1) ELSE NULL END;
      v_orden := v_orden + 1;
      INSERT INTO tmp_rep (orden, f1, t1, t2, t3, n1, n2, n3)
      VALUES (v_orden, TRUNC(r.fecha), 'Venta N.º ' || r.id_venta, r.vendedor, r.cliente,
              r.total, r.umbral, v_veces);
    END LOOP;
    OPEN p_cursor FOR
      SELECT f1 AS "Fecha", t1 AS "Venta", t2 AS "Vendedor", t3 AS "Cliente", n1 AS "Total (S/)",
             n2 AS "Umbral (S/)", n3 AS "Veces el ticket promedio"
        FROM tmp_rep
       ORDER BY orden;
  END c05;

END pkg_rep_control;
/

-- ---------------------------------------------------------------------
-- 8) Permisos para el usuario de la aplicacion y verificacion
-- ---------------------------------------------------------------------
BEGIN
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_rep_basicos     TO kevin_app';
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_rep_especificos TO kevin_app';
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_rep_complejos   TO kevin_app';
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_rep_control     TO kevin_app';
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Aviso: no se pudo dar permiso a KEVIN_APP (' || SQLERRM || ').');
END;
/

-- VERIFICACION: los 4 paquetes y los 5 triggers deben salir en estado VALID.
-- Si alguno sale INVALID, ejecuta:  SELECT * FROM user_errors ORDER BY name, sequence;
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name IN ('PKG_REP_UTIL','PKG_REP_BASICOS','PKG_REP_ESPECIFICOS','PKG_REP_COMPLEJOS','PKG_REP_CONTROL',
                       'TRG_CTRL_PRECIO','TRG_CTRL_STOCK_CRITICO','TRG_CTRL_ANULACION',
                       'TRG_CTRL_CAJA_DIFERENCIA','TRG_CTRL_VENTA_ATIPICA')
 ORDER BY object_type, object_name;
