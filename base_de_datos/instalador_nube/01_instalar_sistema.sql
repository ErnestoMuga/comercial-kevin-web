-- =====================================================================
-- Comercial Kevin - Sistema de Ventas
-- 01_instalar_sistema.sql
--
-- Ejecutar UNA VEZ, en el servidor, despues de 00_crear_usuarios_adb.sql.
-- Conexion: usuario KEVIN (el creado en el paso anterior), mismo servicio _tp con el wallet.
-- Ejecutar con F5 (Run Script).
--
-- Instala:  12 tablas (con auditoria y registro de accesos), 8 paquetes PL/SQL, las series de comprobantes (B001 y F001)
--           y el primer usuario administrador. No carga productos ni clientes
--           (para eso esta 02_datos_demo.sql, opcional).
--
-- Este script NO borra nada: si el sistema ya esta instalado, se detiene
-- sin tocar los datos existentes.
--
-- ANTES DE EJECUTAR: edita los datos del administrador en las lineas DEFINE.
--   * clave_admin: minimo 6 caracteres. Sin el simbolo ampersand ni comillas.
--   * dni_admin: 8 digitos (no se puede cambiar despues desde el sistema).
--   * nombres y apellidos: sin comillas.
-- Cuando termine, vuelve a escribir CAMBIAR en clave_admin.
-- =====================================================================

SET DEFINE ON
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE

DEFINE usuario_admin   = 'admin'
DEFINE dni_admin       = '00000000'
DEFINE nombres_admin   = 'Administrador'
DEFINE apellidos_admin = 'Principal'
DEFINE clave_admin     = 'CAMBIAR'

-- ---------------------------------------------------------------------
-- Verificaciones previas
-- ---------------------------------------------------------------------
DECLARE
  v_n NUMBER;
BEGIN
  IF '&&clave_admin' = 'CAMBIAR' OR LENGTH('&&clave_admin') < 6 THEN
    raise_application_error(-20910, 'Edite las lineas DEFINE al inicio del script: escriba una contrasena de al menos 6 caracteres para el administrador.');
  END IF;
  IF NOT REGEXP_LIKE('&&usuario_admin', '^[a-z0-9._]{4,30}$') THEN
    raise_application_error(-20911, 'El usuario del administrador debe tener de 4 a 30 caracteres: letras minusculas sin tilde, numeros, punto o guion bajo.');
  END IF;
  IF NOT REGEXP_LIKE('&&dni_admin', '^[0-9]{8}$') THEN
    raise_application_error(-20912, 'El DNI del administrador debe tener 8 digitos.');
  END IF;

  SELECT COUNT(*) INTO v_n
    FROM user_tables
   WHERE table_name IN ('CATEGORIA', 'PRODUCTO', 'CLIENTE', 'EMPLEADO', 'VENTA', 'DETALLE_VENTA',
                        'PAGO', 'SERIE_COMPROBANTE', 'COMPROBANTE', 'MOVIMIENTO_STOCK');
  IF v_n > 0 THEN
    raise_application_error(-20913, 'El sistema ya esta instalado en este usuario. Para empezar de cero ejecute 99_desinstalar_adb.sql (como ADMIN) y luego 00_crear_usuarios_adb.sql.');
  END IF;
END;
/

-- =====================================================================
-- TABLAS
-- =====================================================================
-- ---------------------------------------------------------------------
-- CATEGORIA
-- ---------------------------------------------------------------------
CREATE TABLE categoria (
  id_categoria  NUMBER GENERATED ALWAYS AS IDENTITY,
  nombre        VARCHAR2(60)  NOT NULL,
  estado        CHAR(1)       DEFAULT 'A' NOT NULL,
  CONSTRAINT pk_categoria        PRIMARY KEY (id_categoria),
  CONSTRAINT uq_categoria_nombre UNIQUE (nombre),
  CONSTRAINT ck_categoria_estado CHECK (estado IN ('A','I'))
);

-- ---------------------------------------------------------------------
-- PRODUCTO  (unidad_medida: UND = por unidad, KG = por peso)
-- ---------------------------------------------------------------------
CREATE TABLE producto (
  id_producto    NUMBER GENERATED ALWAYS AS IDENTITY,
  codigo         VARCHAR2(30)  NOT NULL,
  nombre         VARCHAR2(120) NOT NULL,
  id_categoria   NUMBER        NOT NULL,
  unidad_medida  VARCHAR2(3)   DEFAULT 'UND' NOT NULL,
  precio_venta   NUMBER(10,2)  NOT NULL,
  stock_actual   NUMBER(12,3)  DEFAULT 0 NOT NULL,
  stock_minimo   NUMBER(12,3)  DEFAULT 0 NOT NULL,
  estado         CHAR(1)       DEFAULT 'A' NOT NULL,
  CONSTRAINT pk_producto           PRIMARY KEY (id_producto),
  CONSTRAINT uq_producto_codigo    UNIQUE (codigo),
  CONSTRAINT fk_producto_categoria FOREIGN KEY (id_categoria) REFERENCES categoria (id_categoria),
  CONSTRAINT ck_producto_unidad    CHECK (unidad_medida IN ('UND','KG')),
  CONSTRAINT ck_producto_precio    CHECK (precio_venta > 0),
  CONSTRAINT ck_producto_stock     CHECK (stock_actual >= 0 AND stock_minimo >= 0),
  CONSTRAINT ck_producto_entero    CHECK (unidad_medida = 'KG' OR stock_actual = TRUNC(stock_actual)),
  CONSTRAINT ck_producto_estado    CHECK (estado IN ('A','I'))
);

-- ---------------------------------------------------------------------
-- CLIENTE  (siempre identificado: DNI, RUC o CE)
-- ---------------------------------------------------------------------
CREATE TABLE cliente (
  id_cliente          NUMBER GENERATED ALWAYS AS IDENTITY,
  tipo_documento      VARCHAR2(3)   NOT NULL,
  numero_documento    VARCHAR2(12)  NOT NULL,
  nombre_razon_social VARCHAR2(150) NOT NULL,
  telefono            VARCHAR2(15),
  direccion           VARCHAR2(200),
  estado              CHAR(1)       DEFAULT 'A' NOT NULL,
  CONSTRAINT pk_cliente        PRIMARY KEY (id_cliente),
  CONSTRAINT uq_cliente_doc    UNIQUE (tipo_documento, numero_documento),
  CONSTRAINT ck_cliente_tipo   CHECK (tipo_documento IN ('DNI','RUC','CE')),
  CONSTRAINT ck_cliente_numdoc CHECK (
       (tipo_documento = 'DNI' AND REGEXP_LIKE(numero_documento, '^[0-9]{8}$'))
    OR (tipo_documento = 'RUC' AND REGEXP_LIKE(numero_documento, '^[0-9]{11}$'))
    OR (tipo_documento = 'CE'  AND REGEXP_LIKE(numero_documento, '^[A-Za-z0-9]{9,12}$'))),
  CONSTRAINT ck_cliente_estado CHECK (estado IN ('A','I'))
);

-- ---------------------------------------------------------------------
-- EMPLEADO  (incluye el acceso al sistema; la clave se guarda como hash SHA-256)
-- ---------------------------------------------------------------------
CREATE TABLE empleado (
  id_empleado  NUMBER GENERATED ALWAYS AS IDENTITY,
  dni          CHAR(8)      NOT NULL,
  nombres      VARCHAR2(80) NOT NULL,
  apellidos    VARCHAR2(80) NOT NULL,
  telefono     VARCHAR2(15),
  usuario      VARCHAR2(30) NOT NULL,
  clave_hash   VARCHAR2(64) NOT NULL,
  rol          VARCHAR2(10) NOT NULL,
  estado       CHAR(1)      DEFAULT 'A' NOT NULL,
  CONSTRAINT pk_empleado         PRIMARY KEY (id_empleado),
  CONSTRAINT uq_empleado_dni     UNIQUE (dni),
  CONSTRAINT uq_empleado_usuario UNIQUE (usuario),
  CONSTRAINT ck_empleado_dni     CHECK (REGEXP_LIKE(dni, '^[0-9]{8}$')),
  CONSTRAINT ck_empleado_rol     CHECK (rol IN ('ADMIN','VENDEDOR')),
  CONSTRAINT ck_empleado_estado  CHECK (estado IN ('A','I'))
);

-- ---------------------------------------------------------------------
-- VENTA  (precios con IGV incluido: total = subtotal (base) + igv)
-- ---------------------------------------------------------------------
CREATE TABLE venta (
  id_venta           NUMBER GENERATED ALWAYS AS IDENTITY,
  fecha_venta        TIMESTAMP     DEFAULT CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS TIMESTAMP) NOT NULL,
  id_cliente         NUMBER        NOT NULL,
  id_empleado        NUMBER        NOT NULL,
  subtotal           NUMBER(12,2)  DEFAULT 0 NOT NULL,
  igv                NUMBER(12,2)  DEFAULT 0 NOT NULL,
  total              NUMBER(12,2)  DEFAULT 0 NOT NULL,
  estado             VARCHAR2(10)  DEFAULT 'EMITIDA' NOT NULL,
  fecha_anulacion    TIMESTAMP,
  id_empleado_anula  NUMBER,
  motivo_anulacion   VARCHAR2(200),
  CONSTRAINT pk_venta          PRIMARY KEY (id_venta),
  CONSTRAINT fk_venta_cliente  FOREIGN KEY (id_cliente)        REFERENCES cliente (id_cliente),
  CONSTRAINT fk_venta_empleado FOREIGN KEY (id_empleado)       REFERENCES empleado (id_empleado),
  CONSTRAINT fk_venta_anula    FOREIGN KEY (id_empleado_anula) REFERENCES empleado (id_empleado),
  CONSTRAINT ck_venta_estado   CHECK (estado IN ('EMITIDA','ANULADA')),
  CONSTRAINT ck_venta_montos   CHECK (subtotal >= 0 AND igv >= 0 AND total = subtotal + igv)
);

-- ---------------------------------------------------------------------
-- DETALLE_VENTA  (cantidad admite decimales para productos por peso)
-- ---------------------------------------------------------------------
CREATE TABLE detalle_venta (
  id_detalle       NUMBER GENERATED ALWAYS AS IDENTITY,
  id_venta         NUMBER       NOT NULL,
  id_producto      NUMBER       NOT NULL,
  cantidad         NUMBER(10,3) NOT NULL,
  precio_unitario  NUMBER(10,2) NOT NULL,
  subtotal         NUMBER(12,2) NOT NULL,
  CONSTRAINT pk_detalle_venta      PRIMARY KEY (id_detalle),
  CONSTRAINT uq_detalle_venta_prod UNIQUE (id_venta, id_producto),
  CONSTRAINT fk_detalle_venta      FOREIGN KEY (id_venta)    REFERENCES venta (id_venta),
  CONSTRAINT fk_detalle_producto   FOREIGN KEY (id_producto) REFERENCES producto (id_producto),
  CONSTRAINT ck_detalle_cantidad   CHECK (cantidad > 0),
  CONSTRAINT ck_detalle_precio     CHECK (precio_unitario > 0),
  CONSTRAINT ck_detalle_subtotal   CHECK (subtotal >= 0)
);

-- ---------------------------------------------------------------------
-- PAGO  (un solo medio de pago por venta, elegido por el cliente)
-- ---------------------------------------------------------------------
CREATE TABLE pago (
  id_pago         NUMBER GENERATED ALWAYS AS IDENTITY,
  id_venta        NUMBER        NOT NULL,
  medio_pago      VARCHAR2(15)  NOT NULL,
  monto_recibido  NUMBER(12,2)  NOT NULL,
  vuelto          NUMBER(12,2)  DEFAULT 0 NOT NULL,
  fecha_pago      TIMESTAMP     DEFAULT CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS TIMESTAMP) NOT NULL,
  estado          VARCHAR2(10)  DEFAULT 'REGISTRADO' NOT NULL,
  CONSTRAINT pk_pago        PRIMARY KEY (id_pago),
  CONSTRAINT uq_pago_venta  UNIQUE (id_venta),
  CONSTRAINT fk_pago_venta  FOREIGN KEY (id_venta) REFERENCES venta (id_venta),
  CONSTRAINT ck_pago_medio  CHECK (medio_pago IN ('EFECTIVO','TARJETA','YAPE_PLIN','TRANSFERENCIA')),
  CONSTRAINT ck_pago_montos CHECK (monto_recibido > 0 AND vuelto >= 0),
  CONSTRAINT ck_pago_estado CHECK (estado IN ('REGISTRADO','ANULADO'))
);

-- ---------------------------------------------------------------------
-- SERIE_COMPROBANTE  (correlativo por tipo de comprobante)
-- ---------------------------------------------------------------------
CREATE TABLE serie_comprobante (
  tipo           VARCHAR2(10) NOT NULL,
  serie          CHAR(4)      NOT NULL,
  ultimo_numero  NUMBER(8)    DEFAULT 0 NOT NULL,
  CONSTRAINT pk_serie_comprobante PRIMARY KEY (tipo),
  CONSTRAINT ck_serie_tipo        CHECK (tipo IN ('BOLETA','FACTURA')),
  CONSTRAINT ck_serie_formato     CHECK ((tipo = 'BOLETA'  AND serie LIKE 'B%')
                                      OR (tipo = 'FACTURA' AND serie LIKE 'F%'))
);

-- ---------------------------------------------------------------------
-- COMPROBANTE  (boleta o factura de cada venta)
-- ---------------------------------------------------------------------
CREATE TABLE comprobante (
  id_comprobante  NUMBER GENERATED ALWAYS AS IDENTITY,
  id_venta        NUMBER       NOT NULL,
  tipo            VARCHAR2(10) NOT NULL,
  serie           CHAR(4)      NOT NULL,
  numero          NUMBER(8)    NOT NULL,
  fecha_emision   TIMESTAMP    DEFAULT CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS TIMESTAMP) NOT NULL,
  estado          VARCHAR2(10) DEFAULT 'EMITIDO' NOT NULL,
  CONSTRAINT pk_comprobante        PRIMARY KEY (id_comprobante),
  CONSTRAINT uq_comprobante_venta  UNIQUE (id_venta),
  CONSTRAINT uq_comprobante_numero UNIQUE (tipo, serie, numero),
  CONSTRAINT fk_comprobante_venta  FOREIGN KEY (id_venta) REFERENCES venta (id_venta),
  CONSTRAINT ck_comprobante_tipo   CHECK (tipo IN ('BOLETA','FACTURA')),
  CONSTRAINT ck_comprobante_estado CHECK (estado IN ('EMITIDO','ANULADO'))
);

-- ---------------------------------------------------------------------
-- MOVIMIENTO_STOCK  (cantidad con signo: ingresos +, salidas -)
-- ---------------------------------------------------------------------
CREATE TABLE movimiento_stock (
  id_movimiento     NUMBER GENERATED ALWAYS AS IDENTITY,
  id_producto       NUMBER        NOT NULL,
  fecha_mov         TIMESTAMP     DEFAULT CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS TIMESTAMP) NOT NULL,
  tipo              VARCHAR2(15)  NOT NULL,
  cantidad          NUMBER(12,3)  NOT NULL,
  stock_resultante  NUMBER(12,3)  NOT NULL,
  id_venta          NUMBER,
  id_empleado       NUMBER        NOT NULL,
  observacion       VARCHAR2(200),
  CONSTRAINT pk_movimiento_stock PRIMARY KEY (id_movimiento),
  CONSTRAINT fk_mov_producto     FOREIGN KEY (id_producto) REFERENCES producto (id_producto),
  CONSTRAINT fk_mov_venta        FOREIGN KEY (id_venta)    REFERENCES venta (id_venta),
  CONSTRAINT fk_mov_empleado     FOREIGN KEY (id_empleado) REFERENCES empleado (id_empleado),
  CONSTRAINT ck_mov_tipo         CHECK (tipo IN ('INGRESO','SALIDA_VENTA','AJUSTE','ANULACION')),
  CONSTRAINT ck_mov_cantidad     CHECK (cantidad <> 0),
  CONSTRAINT ck_mov_signo        CHECK ((tipo IN ('INGRESO','ANULACION') AND cantidad > 0)
                                     OR (tipo = 'SALIDA_VENTA' AND cantidad < 0)
                                     OR  tipo = 'AJUSTE')
);

-- ---------------------------------------------------------------------
-- INDICES de apoyo para consultas frecuentes
-- ---------------------------------------------------------------------
CREATE INDEX ix_producto_categoria ON producto (id_categoria);
CREATE INDEX ix_producto_nombre    ON producto (nombre);
CREATE INDEX ix_cliente_nombre     ON cliente (nombre_razon_social);
CREATE INDEX ix_venta_fecha        ON venta (fecha_venta);
CREATE INDEX ix_venta_cliente      ON venta (id_cliente);
CREATE INDEX ix_venta_empleado     ON venta (id_empleado);
CREATE INDEX ix_detalle_producto   ON detalle_venta (id_producto);
CREATE INDEX ix_mov_producto       ON movimiento_stock (id_producto);
CREATE INDEX ix_mov_venta          ON movimiento_stock (id_venta);

-- =====================================================================
-- AUDITORIA Y CONTROL DE ACCESO (tablas, triggers y paquetes PKG_AUDITORIA_INT / PKG_AUDITORIA)
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) Columnas de control de acceso en EMPLEADO
-- ---------------------------------------------------------------------
DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n
    FROM user_tab_columns
   WHERE table_name = 'EMPLEADO' AND column_name = 'INTENTOS_FALLIDOS';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE 'ALTER TABLE empleado ADD (intentos_fallidos NUMBER(2) DEFAULT 0 NOT NULL, bloqueado_hasta TIMESTAMP)';
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 2) Tablas AUDITORIA y ACCESO_LOG (solo se crean si no existen)
-- ---------------------------------------------------------------------
DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'AUDITORIA';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE '
      CREATE TABLE auditoria (
        id_auditoria    NUMBER GENERATED ALWAYS AS IDENTITY,
        fecha           TIMESTAMP     DEFAULT CAST(SYSTIMESTAMP AT TIME ZONE ''America/Lima'' AS TIMESTAMP) NOT NULL,
        id_empleado     NUMBER,
        usuario_bd      VARCHAR2(128),
        origen          VARCHAR2(64),
        tabla           VARCHAR2(30)  NOT NULL,
        id_registro     NUMBER,
        accion          VARCHAR2(10)  NOT NULL,
        campo           VARCHAR2(40),
        valor_anterior  VARCHAR2(400),
        valor_nuevo     VARCHAR2(400),
        CONSTRAINT pk_auditoria        PRIMARY KEY (id_auditoria),
        CONSTRAINT ck_auditoria_accion CHECK (accion IN (''INSERT'',''UPDATE'',''DELETE''))
      )';
    EXECUTE IMMEDIATE 'CREATE INDEX ix_auditoria_fecha ON auditoria (fecha)';
    EXECUTE IMMEDIATE 'CREATE INDEX ix_auditoria_tabla ON auditoria (tabla, id_registro)';
  END IF;

  SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'ACCESO_LOG';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE '
      CREATE TABLE acceso_log (
        id_acceso    NUMBER GENERATED ALWAYS AS IDENTITY,
        fecha        TIMESTAMP     DEFAULT CAST(SYSTIMESTAMP AT TIME ZONE ''America/Lima'' AS TIMESTAMP) NOT NULL,
        usuario      VARCHAR2(60),
        id_empleado  NUMBER,
        resultado    VARCHAR2(20)  NOT NULL,
        origen       VARCHAR2(64),
        CONSTRAINT pk_acceso_log       PRIMARY KEY (id_acceso),
        CONSTRAINT ck_acceso_resultado CHECK (resultado IN (
          ''EXITO'',''CLAVE_INCORRECTA'',''USUARIO_INEXISTENTE'',''USUARIO_INACTIVO'',
          ''CUENTA_BLOQUEADA'',''BLOQUEO_APLICADO''))
      )';
    EXECUTE IMMEDIATE 'CREATE INDEX ix_acceso_fecha ON acceso_log (fecha)';
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 3) PKG_AUDITORIA_INT (uso interno: lo llaman los triggers y PKG_SEGURIDAD)
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_auditoria_int AS
  -- Politica de bloqueo
  c_max_intentos    CONSTANT PLS_INTEGER := 5;    -- fallos seguidos permitidos
  c_minutos_bloqueo CONSTANT PLS_INTEGER := 15;   -- duracion del bloqueo

  -- Empleado que esta operando en esta sesion de base de datos (NULL = nadie / cambio directo)
  PROCEDURE fijar_actor (p_id_empleado IN NUMBER);

  -- Escribe una fila en AUDITORIA (forma parte de la transaccion en curso)
  PROCEDURE registrar (p_tabla       IN VARCHAR2,
                       p_id_registro IN NUMBER,
                       p_accion      IN VARCHAR2,
                       p_campo       IN VARCHAR2 DEFAULT NULL,
                       p_anterior    IN VARCHAR2 DEFAULT NULL,
                       p_nuevo       IN VARCHAR2 DEFAULT NULL);

  -- Registra un UPDATE solo si el valor realmente cambio
  PROCEDURE comparar (p_tabla       IN VARCHAR2,
                      p_id_registro IN NUMBER,
                      p_campo       IN VARCHAR2,
                      p_anterior    IN VARCHAR2,
                      p_nuevo       IN VARCHAR2);

  -- Transacciones autonomas: se guardan aunque la aplicacion haga ROLLBACK
  PROCEDURE registrar_acceso (p_usuario IN VARCHAR2, p_id_empleado IN NUMBER, p_resultado IN VARCHAR2);
  PROCEDURE fallo_clave      (p_usuario IN VARCHAR2, p_id_empleado IN NUMBER, p_bloqueado OUT VARCHAR2);
  PROCEDURE acceso_exitoso   (p_usuario IN VARCHAR2, p_id_empleado IN NUMBER);
END pkg_auditoria_int;
/

CREATE OR REPLACE PACKAGE BODY pkg_auditoria_int AS

  g_actor NUMBER;

  FUNCTION origen RETURN VARCHAR2 IS
  BEGIN
    RETURN SUBSTR(NVL(SYS_CONTEXT('USERENV', 'IP_ADDRESS'), SYS_CONTEXT('USERENV', 'HOST')), 1, 64);
  END origen;

  PROCEDURE fijar_actor (p_id_empleado IN NUMBER) IS
  BEGIN
    g_actor := p_id_empleado;
  END fijar_actor;

  PROCEDURE registrar (p_tabla       IN VARCHAR2,
                       p_id_registro IN NUMBER,
                       p_accion      IN VARCHAR2,
                       p_campo       IN VARCHAR2 DEFAULT NULL,
                       p_anterior    IN VARCHAR2 DEFAULT NULL,
                       p_nuevo       IN VARCHAR2 DEFAULT NULL) IS
    v_origen VARCHAR2(64) := origen;   -- una funcion propia no se puede usar dentro del SQL: se guarda en una variable
  BEGIN
    INSERT INTO auditoria (id_empleado, usuario_bd, origen, tabla, id_registro, accion,
                           campo, valor_anterior, valor_nuevo)
    VALUES (g_actor, SYS_CONTEXT('USERENV', 'SESSION_USER'), v_origen, p_tabla, p_id_registro, p_accion,
            p_campo, SUBSTR(p_anterior, 1, 400), SUBSTR(p_nuevo, 1, 400));
  END registrar;

  PROCEDURE comparar (p_tabla       IN VARCHAR2,
                      p_id_registro IN NUMBER,
                      p_campo       IN VARCHAR2,
                      p_anterior    IN VARCHAR2,
                      p_nuevo       IN VARCHAR2) IS
  BEGIN
    IF (p_anterior IS NULL AND p_nuevo IS NOT NULL)
       OR (p_anterior IS NOT NULL AND p_nuevo IS NULL)
       OR (p_anterior <> p_nuevo) THEN
      registrar(p_tabla, p_id_registro, 'UPDATE', p_campo, p_anterior, p_nuevo);
    END IF;
  END comparar;

  -- ------------------------------------------------------------------
  PROCEDURE registrar_acceso (p_usuario IN VARCHAR2, p_id_empleado IN NUMBER, p_resultado IN VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
    v_origen VARCHAR2(64) := origen;
  BEGIN
    INSERT INTO acceso_log (usuario, id_empleado, resultado, origen)
    VALUES (SUBSTR(p_usuario, 1, 60), p_id_empleado, p_resultado, v_origen);
    COMMIT;
  END registrar_acceso;

  -- ------------------------------------------------------------------
  PROCEDURE fallo_clave (p_usuario IN VARCHAR2, p_id_empleado IN NUMBER, p_bloqueado OUT VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
    v_intentos empleado.intentos_fallidos%TYPE;
    v_origen   VARCHAR2(64) := origen;
  BEGIN
    UPDATE empleado
       SET intentos_fallidos = intentos_fallidos + 1
     WHERE id_empleado = p_id_empleado
    RETURNING intentos_fallidos INTO v_intentos;

    INSERT INTO acceso_log (usuario, id_empleado, resultado, origen)
    VALUES (SUBSTR(p_usuario, 1, 60), p_id_empleado, 'CLAVE_INCORRECTA', v_origen);

    IF v_intentos >= c_max_intentos THEN
      UPDATE empleado
         SET intentos_fallidos = 0,
             bloqueado_hasta   = CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS TIMESTAMP) + NUMTODSINTERVAL(c_minutos_bloqueo, 'MINUTE')
       WHERE id_empleado = p_id_empleado;

      INSERT INTO acceso_log (usuario, id_empleado, resultado, origen)
      VALUES (SUBSTR(p_usuario, 1, 60), p_id_empleado, 'BLOQUEO_APLICADO', v_origen);
      p_bloqueado := 'S';
    ELSE
      p_bloqueado := 'N';
    END IF;
    COMMIT;
  END fallo_clave;

  -- ------------------------------------------------------------------
  PROCEDURE acceso_exitoso (p_usuario IN VARCHAR2, p_id_empleado IN NUMBER) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
    v_origen VARCHAR2(64) := origen;
  BEGIN
    -- Solo se modifica la fila si hay algo que limpiar (evita bloqueos innecesarios)
    UPDATE empleado
       SET intentos_fallidos = 0,
           bloqueado_hasta   = NULL
     WHERE id_empleado = p_id_empleado
       AND (intentos_fallidos > 0 OR bloqueado_hasta IS NOT NULL);

    INSERT INTO acceso_log (usuario, id_empleado, resultado, origen)
    VALUES (SUBSTR(p_usuario, 1, 60), p_id_empleado, 'EXITO', v_origen);
    COMMIT;
  END acceso_exitoso;

END pkg_auditoria_int;
/

-- ---------------------------------------------------------------------
-- 4) TRIGGERS de auditoria
--    Se ejecutan SIEMPRE, incluso si alguien modifica los datos directamente
--    desde SQL Developer (en ese caso id_empleado queda NULL).
--    No se audita STOCK_ACTUAL: ya queda registrado en MOVIMIENTO_STOCK.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_aud_categoria
AFTER INSERT OR UPDATE OR DELETE ON categoria
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_auditoria_int.registrar('CATEGORIA', :NEW.id_categoria, 'INSERT', NULL, NULL, :NEW.nombre);
  ELSIF DELETING THEN
    pkg_auditoria_int.registrar('CATEGORIA', :OLD.id_categoria, 'DELETE', NULL, :OLD.nombre, NULL);
  ELSE
    pkg_auditoria_int.comparar('CATEGORIA', :NEW.id_categoria, 'nombre', :OLD.nombre, :NEW.nombre);
    pkg_auditoria_int.comparar('CATEGORIA', :NEW.id_categoria, 'estado', :OLD.estado, :NEW.estado);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_producto
AFTER INSERT OR UPDATE OR DELETE ON producto
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_auditoria_int.registrar('PRODUCTO', :NEW.id_producto, 'INSERT', NULL, NULL,
      :NEW.codigo || ' - ' || :NEW.nombre || ' (S/ ' || TO_CHAR(:NEW.precio_venta, 'FM999999990.00') || ')');
  ELSIF DELETING THEN
    pkg_auditoria_int.registrar('PRODUCTO', :OLD.id_producto, 'DELETE', NULL,
      :OLD.codigo || ' - ' || :OLD.nombre, NULL);
  ELSE
    pkg_auditoria_int.comparar('PRODUCTO', :NEW.id_producto, 'codigo', :OLD.codigo, :NEW.codigo);
    pkg_auditoria_int.comparar('PRODUCTO', :NEW.id_producto, 'nombre', :OLD.nombre, :NEW.nombre);
    pkg_auditoria_int.comparar('PRODUCTO', :NEW.id_producto, 'id_categoria', TO_CHAR(:OLD.id_categoria), TO_CHAR(:NEW.id_categoria));
    pkg_auditoria_int.comparar('PRODUCTO', :NEW.id_producto, 'unidad_medida', :OLD.unidad_medida, :NEW.unidad_medida);
    pkg_auditoria_int.comparar('PRODUCTO', :NEW.id_producto, 'precio_venta',
      TO_CHAR(:OLD.precio_venta, 'FM999999990.00'), TO_CHAR(:NEW.precio_venta, 'FM999999990.00'));
    pkg_auditoria_int.comparar('PRODUCTO', :NEW.id_producto, 'stock_minimo',
      TO_CHAR(:OLD.stock_minimo, 'FM999999990.999'), TO_CHAR(:NEW.stock_minimo, 'FM999999990.999'));
    pkg_auditoria_int.comparar('PRODUCTO', :NEW.id_producto, 'estado', :OLD.estado, :NEW.estado);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_cliente
AFTER INSERT OR UPDATE OR DELETE ON cliente
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_auditoria_int.registrar('CLIENTE', :NEW.id_cliente, 'INSERT', NULL, NULL,
      :NEW.tipo_documento || ' ' || :NEW.numero_documento || ' - ' || :NEW.nombre_razon_social);
  ELSIF DELETING THEN
    pkg_auditoria_int.registrar('CLIENTE', :OLD.id_cliente, 'DELETE', NULL,
      :OLD.tipo_documento || ' ' || :OLD.numero_documento || ' - ' || :OLD.nombre_razon_social, NULL);
  ELSE
    pkg_auditoria_int.comparar('CLIENTE', :NEW.id_cliente, 'nombre_razon_social', :OLD.nombre_razon_social, :NEW.nombre_razon_social);
    pkg_auditoria_int.comparar('CLIENTE', :NEW.id_cliente, 'telefono', :OLD.telefono, :NEW.telefono);
    pkg_auditoria_int.comparar('CLIENTE', :NEW.id_cliente, 'direccion', :OLD.direccion, :NEW.direccion);
    pkg_auditoria_int.comparar('CLIENTE', :NEW.id_cliente, 'estado', :OLD.estado, :NEW.estado);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_empleado
AFTER INSERT OR UPDATE OR DELETE ON empleado
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_auditoria_int.registrar('EMPLEADO', :NEW.id_empleado, 'INSERT', NULL, NULL,
      :NEW.usuario || ' (' || :NEW.rol || ')');
  ELSIF DELETING THEN
    pkg_auditoria_int.registrar('EMPLEADO', :OLD.id_empleado, 'DELETE', NULL,
      :OLD.usuario || ' (' || :OLD.rol || ')', NULL);
  ELSE
    pkg_auditoria_int.comparar('EMPLEADO', :NEW.id_empleado, 'dni', :OLD.dni, :NEW.dni);
    pkg_auditoria_int.comparar('EMPLEADO', :NEW.id_empleado, 'nombres', :OLD.nombres, :NEW.nombres);
    pkg_auditoria_int.comparar('EMPLEADO', :NEW.id_empleado, 'apellidos', :OLD.apellidos, :NEW.apellidos);
    pkg_auditoria_int.comparar('EMPLEADO', :NEW.id_empleado, 'telefono', :OLD.telefono, :NEW.telefono);
    pkg_auditoria_int.comparar('EMPLEADO', :NEW.id_empleado, 'usuario', :OLD.usuario, :NEW.usuario);
    pkg_auditoria_int.comparar('EMPLEADO', :NEW.id_empleado, 'rol', :OLD.rol, :NEW.rol);
    pkg_auditoria_int.comparar('EMPLEADO', :NEW.id_empleado, 'estado', :OLD.estado, :NEW.estado);
    -- La clave nunca se copia a la auditoria, solo se deja constancia del cambio
    IF :OLD.clave_hash <> :NEW.clave_hash THEN
      pkg_auditoria_int.registrar('EMPLEADO', :NEW.id_empleado, 'UPDATE', 'clave', NULL, 'contraseña modificada');
    END IF;
  END IF;
END;
/

-- Ventas: se audita el cambio de estado (anulacion) con su motivo
CREATE OR REPLACE TRIGGER trg_aud_venta
AFTER UPDATE OF estado ON venta
FOR EACH ROW
BEGIN
  IF :OLD.estado <> :NEW.estado THEN
    pkg_auditoria_int.registrar('VENTA', :NEW.id_venta, 'UPDATE', 'estado', :OLD.estado,
      :NEW.estado || CASE WHEN :NEW.motivo_anulacion IS NOT NULL THEN ' (' || :NEW.motivo_anulacion || ')' END);
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 5) PKG_AUDITORIA: consultas para el administrador
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_auditoria AS
  -- Cambios registrados. Todos los filtros son opcionales (NULL = sin filtro).
  PROCEDURE listar_cambios (p_id_empleado IN  NUMBER,
                            p_desde       IN  DATE,
                            p_hasta       IN  DATE,
                            p_tabla       IN  VARCHAR2,
                            p_cursor      OUT SYS_REFCURSOR);

  -- Intentos de inicio de sesion. p_resultado: EXITO, CLAVE_INCORRECTA, CUENTA_BLOQUEADA, ...
  PROCEDURE listar_accesos (p_id_empleado IN  NUMBER,
                            p_desde       IN  DATE,
                            p_hasta       IN  DATE,
                            p_resultado   IN  VARCHAR2,
                            p_cursor      OUT SYS_REFCURSOR);
END pkg_auditoria;
/

CREATE OR REPLACE PACKAGE BODY pkg_auditoria AS

  PROCEDURE exigir_admin (p_id_empleado NUMBER) IS
    v_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n
      FROM empleado
     WHERE id_empleado = p_id_empleado AND estado = 'A' AND rol = 'ADMIN';
    IF v_n = 0 THEN
      raise_application_error(-20012, 'Solo el administrador puede consultar la auditoría.');
    END IF;
  END exigir_admin;

  PROCEDURE listar_cambios (p_id_empleado IN  NUMBER,
                            p_desde       IN  DATE,
                            p_hasta       IN  DATE,
                            p_tabla       IN  VARCHAR2,
                            p_cursor      OUT SYS_REFCURSOR) IS
  BEGIN
    exigir_admin(p_id_empleado);

    OPEN p_cursor FOR
      SELECT a.id_auditoria,
             a.fecha,
             NVL(e.usuario, '(directo en la base de datos)') AS usuario,
             e.nombres || ' ' || e.apellidos                 AS nombre,
             a.tabla,
             a.id_registro,
             CASE a.tabla
               WHEN 'PRODUCTO'  THEN (SELECT p.codigo FROM producto p WHERE p.id_producto = a.id_registro)
               WHEN 'CLIENTE'   THEN (SELECT c.tipo_documento || ' ' || c.numero_documento FROM cliente c WHERE c.id_cliente = a.id_registro)
               WHEN 'EMPLEADO'  THEN (SELECT x.usuario FROM empleado x WHERE x.id_empleado = a.id_registro)
               WHEN 'CATEGORIA' THEN (SELECT k.nombre FROM categoria k WHERE k.id_categoria = a.id_registro)
               WHEN 'VENTA'     THEN (SELECT cp.serie || '-' || LPAD(cp.numero, 8, '0') FROM comprobante cp WHERE cp.id_venta = a.id_registro)
               ELSE TO_CHAR(a.id_registro)
             END                                             AS referencia,
             a.accion,
             a.campo,
             a.valor_anterior,
             a.valor_nuevo,
             a.origen,
             a.usuario_bd
        FROM auditoria a
        LEFT JOIN empleado e ON e.id_empleado = a.id_empleado
       WHERE (p_desde IS NULL OR a.fecha >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR a.fecha <  TRUNC(p_hasta) + 1)
         AND (p_tabla IS NULL OR a.tabla = UPPER(TRIM(p_tabla)))
       ORDER BY a.fecha DESC, a.id_auditoria DESC
       FETCH FIRST 500 ROWS ONLY;
  END listar_cambios;

  PROCEDURE listar_accesos (p_id_empleado IN  NUMBER,
                            p_desde       IN  DATE,
                            p_hasta       IN  DATE,
                            p_resultado   IN  VARCHAR2,
                            p_cursor      OUT SYS_REFCURSOR) IS
  BEGIN
    exigir_admin(p_id_empleado);

    OPEN p_cursor FOR
      SELECT l.id_acceso,
             l.fecha,
             l.usuario,
             l.resultado,
             l.origen
        FROM acceso_log l
       WHERE (p_desde     IS NULL OR l.fecha >= TRUNC(p_desde))
         AND (p_hasta     IS NULL OR l.fecha <  TRUNC(p_hasta) + 1)
         AND (p_resultado IS NULL OR l.resultado = UPPER(TRIM(p_resultado)))
       ORDER BY l.fecha DESC, l.id_acceso DESC
       FETCH FIRST 500 ROWS ONLY;
  END listar_accesos;

END pkg_auditoria;
/

-- ---------------------------------------------------------------------
-- 6) Permiso para la aplicacion: solo CONSULTAR (PKG_AUDITORIA_INT queda privado)
-- ---------------------------------------------------------------------
BEGIN
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_auditoria TO kevin_app';
  DBMS_OUTPUT.PUT_LINE('Permiso concedido a KEVIN_APP sobre PKG_AUDITORIA.');
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('AVISO: el usuario KEVIN_APP no existe; no se concedio el permiso (si la aplicacion usa KEVIN, no hace falta).');
END;
/

-- =====================================================================
-- PAQUETES PL/SQL  (seguridad, categoria, producto)
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_seguridad AS
  PROCEDURE login (p_usuario     IN  VARCHAR2,
                   p_clave       IN  VARCHAR2,
                   p_id_empleado OUT NUMBER,
                   p_nombre      OUT VARCHAR2,
                   p_rol         OUT VARCHAR2);

  PROCEDURE exigir_admin (p_id_empleado IN NUMBER);
END pkg_seguridad;
/

CREATE OR REPLACE PACKAGE BODY pkg_seguridad AS

  -- Inicio de sesion con control de intentos fallidos:
  --   * 5 contraseñas incorrectas seguidas bloquean la cuenta 15 minutos
  --     (ver PKG_AUDITORIA_INT.C_MAX_INTENTOS y C_MINUTOS_BLOQUEO).
  --   * Cada intento (exitoso o no) queda en la tabla ACCESO_LOG.
  --   * El contador se guarda con transaccion autonoma, para que no se pierda
  --     cuando la aplicacion hace ROLLBACK por el error.
  PROCEDURE login (p_usuario     IN  VARCHAR2,
                   p_clave       IN  VARCHAR2,
                   p_id_empleado OUT NUMBER,
                   p_nombre      OUT VARCHAR2,
                   p_rol         OUT VARCHAR2) IS
    v_usuario  VARCHAR2(60) := SUBSTR(TRIM(p_usuario), 1, 60);
    v_id       empleado.id_empleado%TYPE;
    v_nombre   VARCHAR2(200);
    v_rol      empleado.rol%TYPE;
    v_clave    empleado.clave_hash%TYPE;
    v_estado   empleado.estado%TYPE;
    v_bloq     empleado.bloqueado_hasta%TYPE;
    v_hash     VARCHAR2(64);
    v_bloqueado VARCHAR2(1);
    v_minutos  NUMBER;
  BEGIN
    pkg_auditoria_int.fijar_actor(NULL);   -- aun no hay empleado identificado

    SELECT RAWTOHEX(STANDARD_HASH(p_clave, 'SHA256')) INTO v_hash FROM dual;

    BEGIN
      SELECT id_empleado, nombres || ' ' || apellidos, rol, clave_hash, estado, bloqueado_hasta
        INTO v_id, v_nombre, v_rol, v_clave, v_estado, v_bloq
        FROM empleado
       WHERE usuario = v_usuario;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        pkg_auditoria_int.registrar_acceso(v_usuario, NULL, 'USUARIO_INEXISTENTE');
        raise_application_error(-20010, 'Usuario o contraseña incorrectos, o usuario inactivo.');
    END;

    IF v_estado <> 'A' THEN
      pkg_auditoria_int.registrar_acceso(v_usuario, v_id, 'USUARIO_INACTIVO');
      raise_application_error(-20010, 'Usuario o contraseña incorrectos, o usuario inactivo.');
    END IF;

    IF v_bloq IS NOT NULL AND v_bloq > CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS TIMESTAMP) THEN
      v_minutos := CEIL((CAST(v_bloq AS DATE) - CAST(CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS TIMESTAMP) AS DATE)) * 1440);
      pkg_auditoria_int.registrar_acceso(v_usuario, v_id, 'CUENTA_BLOQUEADA');
      raise_application_error(-20011, 'La cuenta está bloqueada por intentos fallidos. Intenta de nuevo en '
                                      || GREATEST(v_minutos, 1) || ' minuto(s) o pide a un administrador que la desbloquee.');
    END IF;

    IF v_hash IS NULL OR v_hash <> v_clave THEN
      pkg_auditoria_int.fallo_clave(v_usuario, v_id, v_bloqueado);
      IF v_bloqueado = 'S' THEN
        raise_application_error(-20011, 'Demasiados intentos fallidos: la cuenta se bloqueó por '
                                        || pkg_auditoria_int.c_minutos_bloqueo || ' minutos.');
      END IF;
      raise_application_error(-20010, 'Usuario o contraseña incorrectos, o usuario inactivo.');
    END IF;

    pkg_auditoria_int.acceso_exitoso(v_usuario, v_id);
    p_id_empleado := v_id;
    p_nombre      := v_nombre;
    p_rol         := v_rol;
  END login;

  PROCEDURE exigir_admin (p_id_empleado IN NUMBER) IS
    v_rol empleado.rol%TYPE;
  BEGIN
    SELECT rol INTO v_rol
      FROM empleado
     WHERE id_empleado = p_id_empleado
       AND estado = 'A';

    IF v_rol <> 'ADMIN' THEN
      raise_application_error(-20012, 'Solo el administrador puede realizar esta operación.');
    END IF;
    pkg_auditoria_int.fijar_actor(p_id_empleado);   -- la auditoria sabra quien hizo el cambio
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      raise_application_error(-20012, 'Empleado no válido o inactivo.');
  END exigir_admin;

END pkg_seguridad;
/

-- =====================================================================
-- PKG_CATEGORIA
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_categoria AS
  PROCEDURE insertar (p_id_empleado IN NUMBER, p_nombre IN VARCHAR2, p_id OUT NUMBER);

  PROCEDURE actualizar (p_id_empleado IN NUMBER, p_id IN NUMBER, p_nombre IN VARCHAR2);

  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2);

  PROCEDURE listar (p_texto IN VARCHAR2, p_solo_activos IN VARCHAR2, p_cursor OUT SYS_REFCURSOR);
END pkg_categoria;
/

CREATE OR REPLACE PACKAGE BODY pkg_categoria AS

  FUNCTION nombre_existe (p_nombre VARCHAR2, p_id_excluir NUMBER) RETURN BOOLEAN IS
    v_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n
      FROM categoria
     WHERE UPPER(nombre) = UPPER(p_nombre)
       AND (p_id_excluir IS NULL OR id_categoria <> p_id_excluir);
    RETURN v_n > 0;
  END nombre_existe;

  PROCEDURE insertar (p_id_empleado IN NUMBER, p_nombre IN VARCHAR2, p_id OUT NUMBER) IS
    v_nombre VARCHAR2(200) := TRIM(p_nombre);
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF v_nombre IS NULL OR LENGTH(v_nombre) > 60 THEN
      raise_application_error(-20020, 'El nombre de la categoría es obligatorio (máximo 60 caracteres).');
    END IF;
    IF nombre_existe(v_nombre, NULL) THEN
      raise_application_error(-20021, 'Ya existe una categoría con ese nombre.');
    END IF;

    INSERT INTO categoria (nombre) VALUES (v_nombre)
    RETURNING id_categoria INTO p_id;
  END insertar;

  PROCEDURE actualizar (p_id_empleado IN NUMBER, p_id IN NUMBER, p_nombre IN VARCHAR2) IS
    v_nombre VARCHAR2(200) := TRIM(p_nombre);
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF v_nombre IS NULL OR LENGTH(v_nombre) > 60 THEN
      raise_application_error(-20020, 'El nombre de la categoría es obligatorio (máximo 60 caracteres).');
    END IF;
    IF nombre_existe(v_nombre, p_id) THEN
      raise_application_error(-20021, 'Ya existe una categoría con ese nombre.');
    END IF;

    UPDATE categoria SET nombre = v_nombre WHERE id_categoria = p_id;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20022, 'La categoría no existe.');
    END IF;
  END actualizar;

  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2) IS
    v_activos NUMBER;
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF p_estado IS NULL OR p_estado NOT IN ('A', 'I') THEN
      raise_application_error(-20024, 'Estado inválido: use A (activo) o I (inactivo).');
    END IF;

    IF p_estado = 'I' THEN
      SELECT COUNT(*) INTO v_activos
        FROM producto
       WHERE id_categoria = p_id AND estado = 'A';
      IF v_activos > 0 THEN
        raise_application_error(-20023, 'No se puede desactivar: la categoría tiene productos activos.');
      END IF;
    END IF;

    UPDATE categoria SET estado = p_estado WHERE id_categoria = p_id;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20022, 'La categoría no existe.');
    END IF;
  END cambiar_estado;

  PROCEDURE listar (p_texto IN VARCHAR2, p_solo_activos IN VARCHAR2, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT c.id_categoria,
             c.nombre,
             c.estado,
             (SELECT COUNT(*) FROM producto p
               WHERE p.id_categoria = c.id_categoria AND p.estado = 'A') AS productos_activos
        FROM categoria c
       WHERE (NVL(p_solo_activos, 'N') <> 'S' OR c.estado = 'A')
         AND (p_texto IS NULL OR UPPER(c.nombre) LIKE '%' || UPPER(TRIM(p_texto)) || '%')
       ORDER BY c.nombre;
  END listar;

END pkg_categoria;
/

-- =====================================================================
-- PKG_PRODUCTO
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_producto AS
  PROCEDURE insertar (p_id_empleado  IN  NUMBER,
                      p_codigo       IN  VARCHAR2,
                      p_nombre       IN  VARCHAR2,
                      p_id_categoria IN  NUMBER,
                      p_unidad       IN  VARCHAR2,   -- 'UND' o 'KG'
                      p_precio       IN  NUMBER,
                      p_stock_minimo IN  NUMBER,
                      p_id           OUT NUMBER);

  PROCEDURE actualizar (p_id_empleado  IN NUMBER,
                        p_id           IN NUMBER,
                        p_nombre       IN VARCHAR2,
                        p_id_categoria IN NUMBER,
                        p_precio       IN NUMBER,
                        p_stock_minimo IN NUMBER);

  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2);

  PROCEDURE registrar_ingreso (p_id_empleado IN NUMBER,
                               p_id          IN NUMBER,
                               p_cantidad    IN NUMBER,
                               p_observacion IN VARCHAR2);

  PROCEDURE listar (p_texto        IN  VARCHAR2,
                    p_id_categoria IN  NUMBER,
                    p_solo_activos IN  VARCHAR2,
                    p_cursor       OUT SYS_REFCURSOR);

  PROCEDURE obtener (p_id IN NUMBER, p_cursor OUT SYS_REFCURSOR);
END pkg_producto;
/

CREATE OR REPLACE PACKAGE BODY pkg_producto AS

  -- Validaciones comunes a insertar y actualizar
  PROCEDURE validar_datos (p_nombre       VARCHAR2,
                           p_id_categoria NUMBER,
                           p_unidad       VARCHAR2,
                           p_precio       NUMBER,
                           p_stock_minimo NUMBER) IS
    v_cat NUMBER;
  BEGIN
    IF TRIM(p_nombre) IS NULL OR LENGTH(TRIM(p_nombre)) > 120 THEN
      raise_application_error(-20030, 'El nombre del producto es obligatorio (máximo 120 caracteres).');
    END IF;
    IF p_precio IS NULL OR p_precio <= 0 THEN
      raise_application_error(-20031, 'El precio de venta debe ser mayor a 0.');
    END IF;
    IF p_stock_minimo IS NULL OR p_stock_minimo < 0 THEN
      raise_application_error(-20032, 'El stock mínimo no puede ser negativo.');
    END IF;
    IF p_unidad = 'UND' AND p_stock_minimo <> TRUNC(p_stock_minimo) THEN
      raise_application_error(-20032, 'Los productos por unidad solo admiten stock mínimo entero.');
    END IF;

    SELECT COUNT(*) INTO v_cat
      FROM categoria
     WHERE id_categoria = p_id_categoria AND estado = 'A';
    IF v_cat = 0 THEN
      raise_application_error(-20033, 'La categoría no existe o está inactiva.');
    END IF;
  END validar_datos;

  PROCEDURE insertar (p_id_empleado  IN  NUMBER,
                      p_codigo       IN  VARCHAR2,
                      p_nombre       IN  VARCHAR2,
                      p_id_categoria IN  NUMBER,
                      p_unidad       IN  VARCHAR2,
                      p_precio       IN  NUMBER,
                      p_stock_minimo IN  NUMBER,
                      p_id           OUT NUMBER) IS
    v_codigo VARCHAR2(200) := UPPER(TRIM(p_codigo));
    v_unidad VARCHAR2(20)  := UPPER(TRIM(p_unidad));
    v_n      NUMBER;
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF v_codigo IS NULL OR LENGTH(v_codigo) > 30 THEN
      raise_application_error(-20034, 'El código es obligatorio (máximo 30 caracteres).');
    END IF;
    IF v_unidad IS NULL OR v_unidad NOT IN ('UND', 'KG') THEN
      raise_application_error(-20036, 'Unidad de medida inválida: use UND (unidad) o KG (peso).');
    END IF;

    validar_datos(p_nombre, p_id_categoria, v_unidad, p_precio, p_stock_minimo);

    SELECT COUNT(*) INTO v_n FROM producto WHERE codigo = v_codigo;
    IF v_n > 0 THEN
      raise_application_error(-20035, 'Ya existe un producto con el código ' || v_codigo || '.');
    END IF;

    -- El stock inicial siempre es 0: se carga con registrar_ingreso
    INSERT INTO producto (codigo, nombre, id_categoria, unidad_medida, precio_venta, stock_actual, stock_minimo)
    VALUES (v_codigo, TRIM(p_nombre), p_id_categoria, v_unidad,
            ROUND(p_precio, 2), 0, ROUND(p_stock_minimo, 3))
    RETURNING id_producto INTO p_id;
  END insertar;

  PROCEDURE actualizar (p_id_empleado  IN NUMBER,
                        p_id           IN NUMBER,
                        p_nombre       IN VARCHAR2,
                        p_id_categoria IN NUMBER,
                        p_precio       IN NUMBER,
                        p_stock_minimo IN NUMBER) IS
    v_unidad producto.unidad_medida%TYPE;
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    BEGIN
      SELECT unidad_medida INTO v_unidad FROM producto WHERE id_producto = p_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20037, 'El producto no existe.');
    END;

    validar_datos(p_nombre, p_id_categoria, v_unidad, p_precio, p_stock_minimo);

    -- El código y la unidad de medida no se modifican una vez creado el producto
    UPDATE producto
       SET nombre       = TRIM(p_nombre),
           id_categoria = p_id_categoria,
           precio_venta = ROUND(p_precio, 2),
           stock_minimo = ROUND(p_stock_minimo, 3)
     WHERE id_producto = p_id;
  END actualizar;

  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2) IS
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF p_estado IS NULL OR p_estado NOT IN ('A', 'I') THEN
      raise_application_error(-20024, 'Estado inválido: use A (activo) o I (inactivo).');
    END IF;

    UPDATE producto SET estado = p_estado WHERE id_producto = p_id;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20037, 'El producto no existe.');
    END IF;
  END cambiar_estado;

  PROCEDURE registrar_ingreso (p_id_empleado IN NUMBER,
                               p_id          IN NUMBER,
                               p_cantidad    IN NUMBER,
                               p_observacion IN VARCHAR2) IS
    v_unidad producto.unidad_medida%TYPE;
    v_stock  producto.stock_actual%TYPE;
    v_estado producto.estado%TYPE;
    v_cant   NUMBER;
    v_nuevo  NUMBER;
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    -- Bloquea la fila del producto mientras se actualiza el stock
    BEGIN
      SELECT unidad_medida, stock_actual, estado
        INTO v_unidad, v_stock, v_estado
        FROM producto
       WHERE id_producto = p_id
         FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20037, 'El producto no existe.');
    END;

    IF v_estado <> 'A' THEN
      raise_application_error(-20039, 'El producto está inactivo.');
    END IF;

    v_cant := ROUND(p_cantidad, 3);
    IF v_cant IS NULL OR v_cant <= 0 THEN
      raise_application_error(-20038, 'La cantidad debe ser mayor a 0.');
    END IF;
    IF v_unidad = 'UND' AND v_cant <> TRUNC(v_cant) THEN
      raise_application_error(-20038, 'Los productos por unidad solo admiten cantidades enteras.');
    END IF;

    v_nuevo := v_stock + v_cant;

    UPDATE producto SET stock_actual = v_nuevo WHERE id_producto = p_id;

    INSERT INTO movimiento_stock (id_producto, tipo, cantidad, stock_resultante, id_empleado, observacion)
    VALUES (p_id, 'INGRESO', v_cant, v_nuevo, p_id_empleado,
            SUBSTR(NVL(TRIM(p_observacion), 'Ingreso manual'), 1, 200));
  END registrar_ingreso;

  PROCEDURE listar (p_texto        IN  VARCHAR2,
                    p_id_categoria IN  NUMBER,
                    p_solo_activos IN  VARCHAR2,
                    p_cursor       OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT p.id_producto,
             p.codigo,
             p.nombre,
             p.id_categoria,
             c.nombre AS categoria,
             p.unidad_medida,
             p.precio_venta,
             p.stock_actual,
             p.stock_minimo,
             CASE WHEN p.stock_actual <= p.stock_minimo THEN 'S' ELSE 'N' END AS bajo_stock,
             p.estado
        FROM producto p
        JOIN categoria c ON c.id_categoria = p.id_categoria
       WHERE (NVL(p_solo_activos, 'N') <> 'S' OR p.estado = 'A')
         AND (p_id_categoria IS NULL OR p.id_categoria = p_id_categoria)
         AND (p_texto IS NULL
              OR UPPER(p.nombre) LIKE '%' || UPPER(TRIM(p_texto)) || '%'
              OR UPPER(p.codigo) LIKE '%' || UPPER(TRIM(p_texto)) || '%')
       ORDER BY p.nombre;
  END listar;

  PROCEDURE obtener (p_id IN NUMBER, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT p.id_producto,
             p.codigo,
             p.nombre,
             p.id_categoria,
             c.nombre AS categoria,
             p.unidad_medida,
             p.precio_venta,
             p.stock_actual,
             p.stock_minimo,
             CASE WHEN p.stock_actual <= p.stock_minimo THEN 'S' ELSE 'N' END AS bajo_stock,
             p.estado
        FROM producto p
        JOIN categoria c ON c.id_categoria = p.id_categoria
       WHERE p.id_producto = p_id;
  END obtener;

END pkg_producto;
/

-- =====================================================================
-- PAQUETE DE CLIENTES
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_cliente AS
  PROCEDURE insertar (p_id_empleado      IN  NUMBER,
                      p_tipo_documento   IN  VARCHAR2,   -- DNI, RUC o CE
                      p_numero_documento IN  VARCHAR2,
                      p_nombre           IN  VARCHAR2,   -- nombre o razon social
                      p_telefono         IN  VARCHAR2,
                      p_direccion        IN  VARCHAR2,
                      p_id               OUT NUMBER);

  PROCEDURE actualizar (p_id_empleado IN NUMBER,
                        p_id          IN NUMBER,
                        p_nombre      IN VARCHAR2,
                        p_telefono    IN VARCHAR2,
                        p_direccion   IN VARCHAR2);

  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2);

  PROCEDURE listar (p_texto          IN  VARCHAR2,
                    p_tipo_documento IN  VARCHAR2,   -- NULL = todos
                    p_solo_activos   IN  VARCHAR2,   -- 'S' o 'N'
                    p_cursor         OUT SYS_REFCURSOR);

  -- Busqueda exacta (se usara en la pantalla de ventas)
  PROCEDURE obtener_por_documento (p_tipo_documento   IN  VARCHAR2,
                                   p_numero_documento IN  VARCHAR2,
                                   p_cursor           OUT SYS_REFCURSOR);
END pkg_cliente;
/

CREATE OR REPLACE PACKAGE BODY pkg_cliente AS

  PROCEDURE exigir_empleado (p_id_empleado NUMBER) IS
    v_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n
      FROM empleado
     WHERE id_empleado = p_id_empleado AND estado = 'A';
    IF v_n = 0 THEN
      raise_application_error(-20012, 'Empleado no válido o inactivo.');
    END IF;
    pkg_auditoria_int.fijar_actor(p_id_empleado);   -- la auditoria sabra quien hizo el cambio
  END exigir_empleado;

  PROCEDURE validar_documento (p_tipo VARCHAR2, p_numero VARCHAR2) IS
  BEGIN
    IF p_tipo IS NULL OR p_tipo NOT IN ('DNI', 'RUC', 'CE') THEN
      raise_application_error(-20040, 'Tipo de documento inválido: use DNI, RUC o CE.');
    END IF;

    IF p_tipo = 'DNI' AND (p_numero IS NULL OR NOT REGEXP_LIKE(p_numero, '^[0-9]{8}$')) THEN
      raise_application_error(-20041, 'El DNI debe tener 8 dígitos.');
    ELSIF p_tipo = 'RUC' AND (p_numero IS NULL OR NOT REGEXP_LIKE(p_numero, '^(10|15|17|20)[0-9]{9}$')) THEN
      raise_application_error(-20041, 'El RUC debe tener 11 dígitos y empezar con 10, 15, 17 o 20.');
    ELSIF p_tipo = 'CE' AND (p_numero IS NULL OR NOT REGEXP_LIKE(p_numero, '^[A-Za-z0-9]{9,12}$')) THEN
      raise_application_error(-20041, 'El carné de extranjería debe tener entre 9 y 12 letras o números.');
    END IF;
  END validar_documento;

  PROCEDURE validar_datos (p_nombre VARCHAR2, p_telefono VARCHAR2, p_direccion VARCHAR2) IS
  BEGIN
    IF TRIM(p_nombre) IS NULL OR LENGTH(TRIM(p_nombre)) > 150 THEN
      raise_application_error(-20042, 'El nombre o razón social es obligatorio (máximo 150 caracteres).');
    END IF;
    IF LENGTH(TRIM(p_telefono)) > 15 THEN
      raise_application_error(-20045, 'El teléfono admite como máximo 15 caracteres.');
    END IF;
    IF LENGTH(TRIM(p_direccion)) > 200 THEN
      raise_application_error(-20045, 'La dirección admite como máximo 200 caracteres.');
    END IF;
  END validar_datos;

  PROCEDURE insertar (p_id_empleado      IN  NUMBER,
                      p_tipo_documento   IN  VARCHAR2,
                      p_numero_documento IN  VARCHAR2,
                      p_nombre           IN  VARCHAR2,
                      p_telefono         IN  VARCHAR2,
                      p_direccion        IN  VARCHAR2,
                      p_id               OUT NUMBER) IS
    v_tipo   VARCHAR2(100) := UPPER(TRIM(p_tipo_documento));
    v_numero VARCHAR2(100) := UPPER(TRIM(p_numero_documento));
    v_n      NUMBER;
  BEGIN
    exigir_empleado(p_id_empleado);
    validar_documento(v_tipo, v_numero);
    validar_datos(p_nombre, p_telefono, p_direccion);

    SELECT COUNT(*) INTO v_n
      FROM cliente
     WHERE tipo_documento = v_tipo AND numero_documento = v_numero;
    IF v_n > 0 THEN
      raise_application_error(-20043, 'Ya existe un cliente con ' || v_tipo || ' ' || v_numero || '.');
    END IF;

    INSERT INTO cliente (tipo_documento, numero_documento, nombre_razon_social, telefono, direccion)
    VALUES (v_tipo, v_numero, TRIM(p_nombre), TRIM(p_telefono), TRIM(p_direccion))
    RETURNING id_cliente INTO p_id;
  END insertar;

  PROCEDURE actualizar (p_id_empleado IN NUMBER,
                        p_id          IN NUMBER,
                        p_nombre      IN VARCHAR2,
                        p_telefono    IN VARCHAR2,
                        p_direccion   IN VARCHAR2) IS
  BEGIN
    exigir_empleado(p_id_empleado);
    validar_datos(p_nombre, p_telefono, p_direccion);

    UPDATE cliente
       SET nombre_razon_social = TRIM(p_nombre),
           telefono            = TRIM(p_telefono),
           direccion           = TRIM(p_direccion)
     WHERE id_cliente = p_id;

    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20044, 'El cliente no existe.');
    END IF;
  END actualizar;

  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2) IS
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF p_estado IS NULL OR p_estado NOT IN ('A', 'I') THEN
      raise_application_error(-20024, 'Estado inválido: use A (activo) o I (inactivo).');
    END IF;

    UPDATE cliente SET estado = p_estado WHERE id_cliente = p_id;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20044, 'El cliente no existe.');
    END IF;
  END cambiar_estado;

  PROCEDURE listar (p_texto          IN  VARCHAR2,
                    p_tipo_documento IN  VARCHAR2,
                    p_solo_activos   IN  VARCHAR2,
                    p_cursor         OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT c.id_cliente,
             c.tipo_documento,
             c.numero_documento,
             c.nombre_razon_social,
             c.telefono,
             c.direccion,
             c.estado
        FROM cliente c
       WHERE (NVL(p_solo_activos, 'N') <> 'S' OR c.estado = 'A')
         AND (p_tipo_documento IS NULL OR c.tipo_documento = UPPER(TRIM(p_tipo_documento)))
         AND (p_texto IS NULL
              OR UPPER(c.nombre_razon_social) LIKE '%' || UPPER(TRIM(p_texto)) || '%'
              OR c.numero_documento LIKE '%' || UPPER(TRIM(p_texto)) || '%')
       ORDER BY c.nombre_razon_social;
  END listar;

  PROCEDURE obtener_por_documento (p_tipo_documento   IN  VARCHAR2,
                                   p_numero_documento IN  VARCHAR2,
                                   p_cursor           OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT c.id_cliente,
             c.tipo_documento,
             c.numero_documento,
             c.nombre_razon_social,
             c.telefono,
             c.direccion,
             c.estado
        FROM cliente c
       WHERE c.tipo_documento   = UPPER(TRIM(p_tipo_documento))
         AND c.numero_documento = UPPER(TRIM(p_numero_documento));
  END obtener_por_documento;

END pkg_cliente;
/

-- =====================================================================
-- PAQUETE DE VENTAS
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_venta AS

  PROCEDURE crear (p_id_empleado IN NUMBER, p_id_cliente IN NUMBER, p_id OUT NUMBER);

  PROCEDURE agregar_item (p_id_empleado IN NUMBER,
                          p_id_venta    IN NUMBER,
                          p_id_producto IN NUMBER,
                          p_cantidad    IN NUMBER);

  PROCEDURE finalizar (p_id_empleado     IN  NUMBER,
                       p_id_venta        IN  NUMBER,
                       p_tipo_comprobante IN VARCHAR2,   -- BOLETA o FACTURA
                       p_medio_pago      IN  VARCHAR2,   -- EFECTIVO, TARJETA, YAPE_PLIN, TRANSFERENCIA
                       p_monto_recibido  IN  NUMBER,     -- solo se usa en EFECTIVO
                       p_serie           OUT VARCHAR2,
                       p_numero          OUT NUMBER,
                       p_total           OUT NUMBER);

  PROCEDURE anular (p_id_empleado IN NUMBER, p_id_venta IN NUMBER, p_motivo IN VARCHAR2);

  PROCEDURE listar (p_id_empleado IN  NUMBER,
                    p_desde       IN  DATE,
                    p_hasta       IN  DATE,
                    p_estado      IN  VARCHAR2,   -- EMITIDA, ANULADA o NULL (todas)
                    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE cabecera (p_id_venta IN NUMBER, p_cursor OUT SYS_REFCURSOR);

  PROCEDURE detalle (p_id_venta IN NUMBER, p_cursor OUT SYS_REFCURSOR);

  -- Comprobante en formato ticket (44 columnas). Lo arma Oracle; la aplicacion solo lo muestra.
  -- Un VENDEDOR solo puede ver los tickets de sus propias ventas; el ADMIN, todos.
  PROCEDURE ticket (p_id_empleado IN NUMBER, p_id_venta IN NUMBER, p_texto OUT CLOB);

END pkg_venta;
/

CREATE OR REPLACE PACKAGE BODY pkg_venta AS

  -- ------------------------------------------------------------------
  -- Utilidades privadas
  -- ------------------------------------------------------------------
  PROCEDURE exigir_empleado (p_id_empleado NUMBER) IS
    v_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n
      FROM empleado
     WHERE id_empleado = p_id_empleado AND estado = 'A';
    IF v_n = 0 THEN
      raise_application_error(-20012, 'Empleado no válido o inactivo.');
    END IF;
    pkg_auditoria_int.fijar_actor(p_id_empleado);   -- la auditoria sabra quien hizo el cambio
  END exigir_empleado;

  -- Bloquea la venta y verifica que aun se pueda modificar (no finalizada ni anulada)
  PROCEDURE validar_venta_abierta (p_id_venta NUMBER) IS
    v_estado venta.estado%TYPE;
    v_n      NUMBER;
  BEGIN
    BEGIN
      SELECT estado INTO v_estado
        FROM venta
       WHERE id_venta = p_id_venta
         FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20050, 'La venta no existe.');
    END;

    SELECT COUNT(*) INTO v_n FROM comprobante WHERE id_venta = p_id_venta;
    IF v_estado <> 'EMITIDA' OR v_n > 0 THEN
      raise_application_error(-20050, 'La venta ya fue finalizada y no admite cambios.');
    END IF;
  END validar_venta_abierta;

  -- Numero sin ceros sobrantes: 97.500 -> 97.5   100 -> 100
  FUNCTION fmt (p_n NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN RTRIM(TO_CHAR(p_n, 'FM999999990.999'), '.');
  END fmt;

  -- ------------------------------------------------------------------
  -- 1) Crear la cabecera
  -- ------------------------------------------------------------------
  PROCEDURE crear (p_id_empleado IN NUMBER, p_id_cliente IN NUMBER, p_id OUT NUMBER) IS
    v_n NUMBER;
  BEGIN
    exigir_empleado(p_id_empleado);

    SELECT COUNT(*) INTO v_n
      FROM cliente
     WHERE id_cliente = p_id_cliente AND estado = 'A';
    IF v_n = 0 THEN
      raise_application_error(-20058, 'El cliente no existe o está inactivo.');
    END IF;

    INSERT INTO venta (id_cliente, id_empleado)
    VALUES (p_id_cliente, p_id_empleado)
    RETURNING id_venta INTO p_id;
  END crear;

  -- ------------------------------------------------------------------
  -- 2) Agregar un producto: valida, guarda el detalle y descuenta el stock
  -- ------------------------------------------------------------------
  PROCEDURE agregar_item (p_id_empleado IN NUMBER,
                          p_id_venta    IN NUMBER,
                          p_id_producto IN NUMBER,
                          p_cantidad    IN NUMBER) IS
    v_nombre producto.nombre%TYPE;
    v_unidad producto.unidad_medida%TYPE;
    v_precio producto.precio_venta%TYPE;
    v_stock  producto.stock_actual%TYPE;
    v_estado producto.estado%TYPE;
    v_cant   NUMBER;
    v_nuevo  NUMBER;
    v_n      NUMBER;
  BEGIN
    exigir_empleado(p_id_empleado);
    validar_venta_abierta(p_id_venta);

    -- Bloquea la fila del producto mientras se descuenta el stock
    BEGIN
      SELECT nombre, unidad_medida, precio_venta, stock_actual, estado
        INTO v_nombre, v_unidad, v_precio, v_stock, v_estado
        FROM producto
       WHERE id_producto = p_id_producto
         FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20037, 'El producto no existe.');
    END;

    IF v_estado <> 'A' THEN
      raise_application_error(-20039, 'El producto "' || v_nombre || '" está inactivo.');
    END IF;

    v_cant := ROUND(p_cantidad, 3);
    IF v_cant IS NULL OR v_cant <= 0 THEN
      raise_application_error(-20051, 'La cantidad debe ser mayor a 0.');
    END IF;
    IF v_unidad = 'UND' AND v_cant <> TRUNC(v_cant) THEN
      raise_application_error(-20051, 'El producto "' || v_nombre || '" se vende por unidad: la cantidad debe ser entera.');
    END IF;

    SELECT COUNT(*) INTO v_n
      FROM detalle_venta
     WHERE id_venta = p_id_venta AND id_producto = p_id_producto;
    IF v_n > 0 THEN
      raise_application_error(-20059, 'El producto "' || v_nombre || '" ya está en la venta.');
    END IF;

    IF v_stock < v_cant THEN
      raise_application_error(-20052, 'Stock insuficiente de "' || v_nombre || '": disponible ' || fmt(v_stock) || '.');
    END IF;

    v_nuevo := v_stock - v_cant;

    INSERT INTO detalle_venta (id_venta, id_producto, cantidad, precio_unitario, subtotal)
    VALUES (p_id_venta, p_id_producto, v_cant, v_precio, ROUND(v_cant * v_precio, 2));

    UPDATE producto SET stock_actual = v_nuevo WHERE id_producto = p_id_producto;

    INSERT INTO movimiento_stock (id_producto, tipo, cantidad, stock_resultante, id_venta, id_empleado, observacion)
    VALUES (p_id_producto, 'SALIDA_VENTA', -v_cant, v_nuevo, p_id_venta, p_id_empleado, 'Venta #' || p_id_venta);
  END agregar_item;

  -- ------------------------------------------------------------------
  -- 3) Finalizar: totales, pago y comprobante
  -- ------------------------------------------------------------------
  PROCEDURE finalizar (p_id_empleado      IN  NUMBER,
                       p_id_venta         IN  NUMBER,
                       p_tipo_comprobante IN  VARCHAR2,
                       p_medio_pago       IN  VARCHAR2,
                       p_monto_recibido   IN  NUMBER,
                       p_serie            OUT VARCHAR2,
                       p_numero           OUT NUMBER,
                       p_total            OUT NUMBER) IS
    v_tipo     VARCHAR2(50) := UPPER(TRIM(p_tipo_comprobante));
    v_medio    VARCHAR2(50) := UPPER(TRIM(p_medio_pago));
    v_items    NUMBER;
    v_total    NUMBER;
    v_igv      NUMBER;
    v_subtotal NUMBER;
    v_doc      cliente.tipo_documento%TYPE;
    v_monto    NUMBER;
    v_vuelto   NUMBER;
  BEGIN
    exigir_empleado(p_id_empleado);
    validar_venta_abierta(p_id_venta);

    IF v_tipo IS NULL OR v_tipo NOT IN ('BOLETA', 'FACTURA') THEN
      raise_application_error(-20055, 'Tipo de comprobante inválido: use BOLETA o FACTURA.');
    END IF;
    IF v_medio IS NULL OR v_medio NOT IN ('EFECTIVO', 'TARJETA', 'YAPE_PLIN', 'TRANSFERENCIA') THEN
      raise_application_error(-20055, 'Medio de pago inválido.');
    END IF;

    SELECT COUNT(*), NVL(SUM(subtotal), 0)
      INTO v_items, v_total
      FROM detalle_venta
     WHERE id_venta = p_id_venta;
    IF v_items = 0 THEN
      raise_application_error(-20053, 'La venta no tiene productos.');
    END IF;

    SELECT c.tipo_documento INTO v_doc
      FROM venta v
      JOIN cliente c ON c.id_cliente = v.id_cliente
     WHERE v.id_venta = p_id_venta;
    IF v_tipo = 'FACTURA' AND v_doc <> 'RUC' THEN
      raise_application_error(-20054, 'La factura solo se emite a clientes con RUC. Use boleta para este cliente.');
    END IF;

    -- Precios con IGV incluido
    v_igv      := ROUND(v_total / 1.18 * 0.18, 2);
    v_subtotal := v_total - v_igv;

    IF v_medio = 'EFECTIVO' THEN
      IF p_monto_recibido IS NULL OR p_monto_recibido < v_total THEN
        raise_application_error(-20056, 'El monto recibido (S/ ' || TO_CHAR(NVL(p_monto_recibido, 0), 'FM999990.00')
                                        || ') es menor al total (S/ ' || TO_CHAR(v_total, 'FM999990.00') || ').');
      END IF;
      v_monto  := ROUND(p_monto_recibido, 2);
      v_vuelto := v_monto - v_total;
    ELSE
      v_monto  := v_total;
      v_vuelto := 0;
    END IF;

    INSERT INTO pago (id_venta, medio_pago, monto_recibido, vuelto)
    VALUES (p_id_venta, v_medio, v_monto, v_vuelto);

    -- El UPDATE bloquea la serie hasta el COMMIT: evita numeros repetidos
    UPDATE serie_comprobante
       SET ultimo_numero = ultimo_numero + 1
     WHERE tipo = v_tipo
    RETURNING serie, ultimo_numero INTO p_serie, p_numero;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20055, 'No hay una serie configurada para ' || v_tipo || '.');
    END IF;

    INSERT INTO comprobante (id_venta, tipo, serie, numero)
    VALUES (p_id_venta, v_tipo, p_serie, p_numero);

    UPDATE venta
       SET subtotal = v_subtotal,
           igv      = v_igv,
           total    = v_total
     WHERE id_venta = p_id_venta;

    p_total := v_total;
  END finalizar;

  -- ------------------------------------------------------------------
  -- Anular: devuelve el stock y marca venta, pago y comprobante como anulados
  -- ------------------------------------------------------------------
  PROCEDURE anular (p_id_empleado IN NUMBER, p_id_venta IN NUMBER, p_motivo IN VARCHAR2) IS
    v_estado venta.estado%TYPE;
    v_motivo VARCHAR2(500) := TRIM(p_motivo);
    v_stock  producto.stock_actual%TYPE;
    v_nuevo  NUMBER;
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF v_motivo IS NULL OR LENGTH(v_motivo) > 200 THEN
      raise_application_error(-20060, 'El motivo de anulación es obligatorio (máximo 200 caracteres).');
    END IF;

    BEGIN
      SELECT estado INTO v_estado
        FROM venta
       WHERE id_venta = p_id_venta
         FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20050, 'La venta no existe.');
    END;

    IF v_estado = 'ANULADA' THEN
      raise_application_error(-20057, 'La venta ya está anulada.');
    END IF;

    -- Se recorren los productos en orden de id para evitar bloqueos cruzados
    FOR d IN (SELECT id_producto, cantidad
                FROM detalle_venta
               WHERE id_venta = p_id_venta
               ORDER BY id_producto)
    LOOP
      SELECT stock_actual INTO v_stock
        FROM producto
       WHERE id_producto = d.id_producto
         FOR UPDATE;

      v_nuevo := v_stock + d.cantidad;

      UPDATE producto SET stock_actual = v_nuevo WHERE id_producto = d.id_producto;

      INSERT INTO movimiento_stock (id_producto, tipo, cantidad, stock_resultante, id_venta, id_empleado, observacion)
      VALUES (d.id_producto, 'ANULACION', d.cantidad, v_nuevo, p_id_venta, p_id_empleado,
              'Anulación de venta #' || p_id_venta);
    END LOOP;

    UPDATE venta
       SET estado            = 'ANULADA',
           fecha_anulacion   = CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS TIMESTAMP),
           id_empleado_anula = p_id_empleado,
           motivo_anulacion  = v_motivo
     WHERE id_venta = p_id_venta;

    UPDATE comprobante SET estado = 'ANULADO'  WHERE id_venta = p_id_venta;
    UPDATE pago        SET estado = 'ANULADO'  WHERE id_venta = p_id_venta;
  END anular;

  -- ------------------------------------------------------------------
  -- Consultas
  -- ------------------------------------------------------------------
  PROCEDURE listar (p_id_empleado IN  NUMBER,
                    p_desde       IN  DATE,
                    p_hasta       IN  DATE,
                    p_estado      IN  VARCHAR2,
                    p_cursor      OUT SYS_REFCURSOR) IS
    v_rol empleado.rol%TYPE;
  BEGIN
    BEGIN
      SELECT rol INTO v_rol
        FROM empleado
       WHERE id_empleado = p_id_empleado AND estado = 'A';
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20012, 'Empleado no válido o inactivo.');
    END;

    OPEN p_cursor FOR
      SELECT v.id_venta,
             v.fecha_venta,
             cp.tipo                                    AS tipo_comprobante,
             cp.serie || '-' || LPAD(cp.numero, 8, '0') AS comprobante,
             c.nombre_razon_social                      AS cliente,
             e.nombres || ' ' || e.apellidos            AS vendedor,
             v.total,
             pg.medio_pago,
             v.estado
        FROM venta v
        JOIN cliente  c  ON c.id_cliente  = v.id_cliente
        JOIN empleado e  ON e.id_empleado = v.id_empleado
        JOIN comprobante cp ON cp.id_venta = v.id_venta
        LEFT JOIN pago pg   ON pg.id_venta = v.id_venta
       WHERE (p_desde  IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta  IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
         AND (p_estado IS NULL OR v.estado = p_estado)
         AND (v_rol = 'ADMIN' OR v.id_empleado = p_id_empleado)
       ORDER BY v.fecha_venta DESC;
  END listar;

  PROCEDURE cabecera (p_id_venta IN NUMBER, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT v.id_venta,
             v.fecha_venta,
             cp.tipo                          AS tipo_comprobante,
             cp.serie,
             cp.numero,
             c.tipo_documento,
             c.numero_documento,
             c.nombre_razon_social            AS cliente,
             c.direccion,
             e.nombres || ' ' || e.apellidos  AS vendedor,
             v.subtotal,
             v.igv,
             v.total,
             pg.medio_pago,
             pg.monto_recibido,
             pg.vuelto,
             v.estado,
             v.motivo_anulacion
        FROM venta v
        JOIN cliente  c  ON c.id_cliente  = v.id_cliente
        JOIN empleado e  ON e.id_empleado = v.id_empleado
        JOIN comprobante cp ON cp.id_venta = v.id_venta
        LEFT JOIN pago pg   ON pg.id_venta = v.id_venta
       WHERE v.id_venta = p_id_venta;
  END cabecera;

  PROCEDURE detalle (p_id_venta IN NUMBER, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT p.codigo,
             p.nombre,
             p.unidad_medida,
             d.cantidad,
             d.precio_unitario,
             d.subtotal
        FROM detalle_venta d
        JOIN producto p ON p.id_producto = d.id_producto
       WHERE d.id_venta = p_id_venta
       ORDER BY d.id_detalle;
  END detalle;

  -- ------------------------------------------------------------------
  -- Ticket: el comprobante se arma completo dentro de Oracle
  -- ------------------------------------------------------------------
  PROCEDURE ticket (p_id_empleado IN NUMBER, p_id_venta IN NUMBER, p_texto OUT CLOB) IS
    c_ancho CONSTANT PLS_INTEGER  := 44;
    c_nl    CONSTANT VARCHAR2(1)  := CHR(10);
    c_raya  CONSTANT VARCHAR2(44) := RPAD('-', 44, '-');

    v_rol empleado.rol%TYPE;

    CURSOR c_cab IS
      SELECT v.id_empleado, v.fecha_venta, v.estado, v.motivo_anulacion,
             v.subtotal, v.igv, v.total,
             cp.tipo AS tipo_comprobante, cp.serie, cp.numero,
             c.tipo_documento, c.numero_documento, c.nombre_razon_social AS cliente, c.direccion,
             e.nombres || ' ' || e.apellidos AS vendedor,
             pg.medio_pago, pg.monto_recibido, pg.vuelto
        FROM venta v
        JOIN cliente  c  ON c.id_cliente  = v.id_cliente
        JOIN empleado e  ON e.id_empleado = v.id_empleado
        JOIN comprobante cp ON cp.id_venta = v.id_venta
        LEFT JOIN pago pg   ON pg.id_venta = v.id_venta
       WHERE v.id_venta = p_id_venta;
    r c_cab%ROWTYPE;

    -- Formatos con separador decimal fijo (punto), sin depender de la configuracion regional
    FUNCTION dinero (p_n NUMBER) RETURN VARCHAR2 IS
    BEGIN
      RETURN TO_CHAR(p_n, 'FM999999990.00', 'NLS_NUMERIC_CHARACTERS=''.,''');
    END dinero;

    FUNCTION cant (p_n NUMBER) RETURN VARCHAR2 IS
    BEGIN
      RETURN RTRIM(TO_CHAR(p_n, 'FM999999990.999', 'NLS_NUMERIC_CHARACTERS=''.,'''), '.');
    END cant;

    FUNCTION cortar (p_s VARCHAR2, p_max PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
      RETURN SUBSTR(p_s, 1, p_max);
    END cortar;

    PROCEDURE linea (p_s VARCHAR2) IS
      v_s VARCHAR2(400) := p_s || c_nl;
    BEGIN
      DBMS_LOB.WRITEAPPEND(p_texto, LENGTH(v_s), v_s);
    END linea;

    PROCEDURE centro (p_s VARCHAR2) IS
    BEGIN
      linea(LPAD(' ', GREATEST(0, TRUNC((c_ancho - LENGTH(p_s)) / 2))) || p_s);
    END centro;

    PROCEDURE par (p_etiqueta VARCHAR2, p_valor VARCHAR2) IS
    BEGIN
      linea(RPAD(p_etiqueta, c_ancho - 12) || LPAD(p_valor, 12));
    END par;

  BEGIN
    BEGIN
      SELECT rol INTO v_rol
        FROM empleado
       WHERE id_empleado = p_id_empleado AND estado = 'A';
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20012, 'Empleado no válido o inactivo.');
    END;

    OPEN c_cab;
    FETCH c_cab INTO r;
    IF c_cab%NOTFOUND THEN
      CLOSE c_cab;
      raise_application_error(-20050, 'La venta no existe o aún no tiene comprobante.');
    END IF;
    CLOSE c_cab;

    IF v_rol <> 'ADMIN' AND r.id_empleado <> p_id_empleado THEN
      raise_application_error(-20012, 'No tiene permiso para ver el comprobante de otro vendedor.');
    END IF;

    DBMS_LOB.CREATETEMPORARY(p_texto, TRUE);

    centro('COMERCIAL KEVIN');
    centro(CASE r.tipo_comprobante WHEN 'BOLETA' THEN 'BOLETA DE VENTA' ELSE 'FACTURA' END);
    centro(r.serie || '-' || LPAD(r.numero, 8, '0'));
    IF r.estado = 'ANULADA' THEN
      centro('*** ANULADO ***');
    END IF;
    linea(c_raya);

    linea(RPAD('Fecha:', 11)   || TO_CHAR(r.fecha_venta, 'DD/MM/YYYY HH24:MI'));
    linea(RPAD('Cliente:', 11) || cortar(r.cliente, c_ancho - 11));
    linea(RPAD(r.tipo_documento || ':', 11) || r.numero_documento);
    IF r.tipo_comprobante = 'FACTURA' AND r.direccion IS NOT NULL THEN
      linea(RPAD('Dirección:', 11) || cortar(r.direccion, c_ancho - 11));
    END IF;
    linea(RPAD('Atendió:', 11) || cortar(r.vendedor, c_ancho - 11));
    linea(c_raya);

    FOR it IN (SELECT p.nombre, p.unidad_medida, d.cantidad, d.precio_unitario, d.subtotal
                 FROM detalle_venta d
                 JOIN producto p ON p.id_producto = d.id_producto
                WHERE d.id_venta = p_id_venta
                ORDER BY d.id_detalle)
    LOOP
      linea(cortar(it.nombre, c_ancho));
      par('  ' || cant(it.cantidad) || CASE it.unidad_medida WHEN 'KG' THEN ' kg' ELSE ' und' END
          || ' x ' || dinero(it.precio_unitario),
          dinero(it.subtotal));
    END LOOP;
    linea(c_raya);

    par('Subtotal (base imponible):', dinero(r.subtotal));
    par('IGV (18%):', dinero(r.igv));
    par('TOTAL S/', dinero(r.total));
    linea(c_raya);

    linea(RPAD('Pago:', 11) || CASE r.medio_pago
                                 WHEN 'EFECTIVO'      THEN 'Efectivo'
                                 WHEN 'TARJETA'       THEN 'Tarjeta'
                                 WHEN 'YAPE_PLIN'     THEN 'Yape / Plin'
                                 WHEN 'TRANSFERENCIA' THEN 'Transferencia'
                                 ELSE r.medio_pago
                               END);
    IF r.medio_pago = 'EFECTIVO' THEN
      par('Recibido:', dinero(r.monto_recibido));
      par('Vuelto:', dinero(r.vuelto));
    END IF;

    IF r.estado = 'ANULADA' AND r.motivo_anulacion IS NOT NULL THEN
      linea(c_raya);
      linea('Motivo de anulación:');
      linea(cortar(r.motivo_anulacion, c_ancho));
    END IF;

    linea(c_raya);
    centro('¡Gracias por su compra!');
    centro('Comprobante interno del sistema');
  END ticket;

END pkg_venta;
/

-- =====================================================================
-- PAQUETE DE EMPLEADOS
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_empleado AS

  PROCEDURE insertar (p_id_empleado IN  NUMBER,
                      p_dni         IN  VARCHAR2,
                      p_nombres     IN  VARCHAR2,
                      p_apellidos   IN  VARCHAR2,
                      p_telefono    IN  VARCHAR2,
                      p_usuario     IN  VARCHAR2,
                      p_clave       IN  VARCHAR2,
                      p_rol         IN  VARCHAR2,   -- ADMIN o VENDEDOR
                      p_id          OUT NUMBER);

  PROCEDURE actualizar (p_id_empleado IN NUMBER,
                        p_id          IN NUMBER,
                        p_nombres     IN VARCHAR2,
                        p_apellidos   IN VARCHAR2,
                        p_telefono    IN VARCHAR2,
                        p_rol         IN VARCHAR2);

  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2);

  -- El ADMIN define una contraseña nueva para otro empleado
  PROCEDURE restablecer_clave (p_id_empleado IN NUMBER, p_id IN NUMBER, p_clave_nueva IN VARCHAR2);

  -- Cada empleado cambia su propia contraseña
  PROCEDURE cambiar_mi_clave (p_id_empleado IN NUMBER, p_clave_actual IN VARCHAR2, p_clave_nueva IN VARCHAR2);

  -- El ADMIN quita el bloqueo por intentos fallidos de un empleado
  PROCEDURE desbloquear (p_id_empleado IN NUMBER, p_id IN NUMBER);

  PROCEDURE listar (p_id_empleado  IN  NUMBER,
                    p_texto        IN  VARCHAR2,
                    p_rol          IN  VARCHAR2,   -- NULL = todos
                    p_solo_activos IN  VARCHAR2,   -- 'S' o 'N'
                    p_cursor       OUT SYS_REFCURSOR);

END pkg_empleado;
/

CREATE OR REPLACE PACKAGE BODY pkg_empleado AS

  -- STANDARD_HASH es una funcion de SQL: se invoca con un SELECT. Esta funcion
  -- se usa solo en codigo PL/SQL (nunca dentro de un INSERT/UPDATE/SELECT).
  FUNCTION hash (p_clave VARCHAR2) RETURN VARCHAR2 IS
    v_hash VARCHAR2(64);
  BEGIN
    SELECT RAWTOHEX(STANDARD_HASH(p_clave, 'SHA256')) INTO v_hash FROM dual;
    RETURN v_hash;
  END hash;

  PROCEDURE validar_clave (p_clave VARCHAR2) IS
  BEGIN
    IF p_clave IS NULL OR LENGTH(p_clave) < 6 OR LENGTH(p_clave) > 40 THEN
      raise_application_error(-20073, 'La contraseña debe tener entre 6 y 40 caracteres.');
    END IF;
  END validar_clave;

  PROCEDURE validar_rol (p_rol VARCHAR2) IS
  BEGIN
    IF p_rol IS NULL OR p_rol NOT IN ('ADMIN', 'VENDEDOR') THEN
      raise_application_error(-20074, 'Rol inválido: use ADMIN o VENDEDOR.');
    END IF;
  END validar_rol;

  PROCEDURE validar_datos (p_nombres VARCHAR2, p_apellidos VARCHAR2, p_telefono VARCHAR2) IS
  BEGIN
    IF TRIM(p_nombres) IS NULL OR LENGTH(TRIM(p_nombres)) > 80 THEN
      raise_application_error(-20071, 'Los nombres son obligatorios (máximo 80 caracteres).');
    END IF;
    IF TRIM(p_apellidos) IS NULL OR LENGTH(TRIM(p_apellidos)) > 80 THEN
      raise_application_error(-20071, 'Los apellidos son obligatorios (máximo 80 caracteres).');
    END IF;
    IF LENGTH(TRIM(p_telefono)) > 15 THEN
      raise_application_error(-20071, 'El teléfono admite como máximo 15 caracteres.');
    END IF;
  END validar_datos;

  -- ------------------------------------------------------------------
  PROCEDURE insertar (p_id_empleado IN  NUMBER,
                      p_dni         IN  VARCHAR2,
                      p_nombres     IN  VARCHAR2,
                      p_apellidos   IN  VARCHAR2,
                      p_telefono    IN  VARCHAR2,
                      p_usuario     IN  VARCHAR2,
                      p_clave       IN  VARCHAR2,
                      p_rol         IN  VARCHAR2,
                      p_id          OUT NUMBER) IS
    v_dni     VARCHAR2(100) := TRIM(p_dni);
    v_usuario VARCHAR2(100) := LOWER(TRIM(p_usuario));
    v_rol     VARCHAR2(100) := UPPER(TRIM(p_rol));
    v_n       NUMBER;
    v_hash    VARCHAR2(64);
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF v_dni IS NULL OR NOT REGEXP_LIKE(v_dni, '^[0-9]{8}$') THEN
      raise_application_error(-20070, 'El DNI debe tener 8 dígitos.');
    END IF;
    validar_datos(p_nombres, p_apellidos, p_telefono);
    IF v_usuario IS NULL OR NOT REGEXP_LIKE(v_usuario, '^[a-z0-9._]{4,30}$') THEN
      raise_application_error(-20072, 'El usuario debe tener de 4 a 30 caracteres: letras sin tilde, números, punto o guion bajo.');
    END IF;
    validar_clave(p_clave);
    validar_rol(v_rol);
    v_hash := hash(p_clave);

    SELECT COUNT(*) INTO v_n FROM empleado WHERE dni = v_dni;
    IF v_n > 0 THEN
      raise_application_error(-20075, 'Ya existe un empleado con el DNI ' || v_dni || '.');
    END IF;
    SELECT COUNT(*) INTO v_n FROM empleado WHERE usuario = v_usuario;
    IF v_n > 0 THEN
      raise_application_error(-20076, 'El usuario "' || v_usuario || '" ya está en uso.');
    END IF;

    INSERT INTO empleado (dni, nombres, apellidos, telefono, usuario, clave_hash, rol)
    VALUES (v_dni, TRIM(p_nombres), TRIM(p_apellidos), TRIM(p_telefono), v_usuario, v_hash, v_rol)
    RETURNING id_empleado INTO p_id;
  END insertar;

  -- ------------------------------------------------------------------
  PROCEDURE actualizar (p_id_empleado IN NUMBER,
                        p_id          IN NUMBER,
                        p_nombres     IN VARCHAR2,
                        p_apellidos   IN VARCHAR2,
                        p_telefono    IN VARCHAR2,
                        p_rol         IN VARCHAR2) IS
    v_rol     VARCHAR2(100) := UPPER(TRIM(p_rol));
    v_rol_ant empleado.rol%TYPE;
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);
    validar_datos(p_nombres, p_apellidos, p_telefono);
    validar_rol(v_rol);

    BEGIN
      SELECT rol INTO v_rol_ant FROM empleado WHERE id_empleado = p_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20081, 'El empleado no existe.');
    END;

    IF p_id = p_id_empleado AND v_rol <> v_rol_ant THEN
      raise_application_error(-20077, 'No puedes cambiar tu propio rol. Pídelo a otro administrador.');
    END IF;

    UPDATE empleado
       SET nombres   = TRIM(p_nombres),
           apellidos = TRIM(p_apellidos),
           telefono  = TRIM(p_telefono),
           rol       = v_rol
     WHERE id_empleado = p_id;
  END actualizar;

  -- ------------------------------------------------------------------
  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2) IS
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF p_estado IS NULL OR p_estado NOT IN ('A', 'I') THEN
      raise_application_error(-20024, 'Estado inválido: use A (activo) o I (inactivo).');
    END IF;
    IF p_id = p_id_empleado AND p_estado = 'I' THEN
      raise_application_error(-20079, 'No puedes desactivar tu propia cuenta.');
    END IF;

    UPDATE empleado SET estado = p_estado WHERE id_empleado = p_id;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20081, 'El empleado no existe.');
    END IF;
  END cambiar_estado;

  -- ------------------------------------------------------------------
  PROCEDURE restablecer_clave (p_id_empleado IN NUMBER, p_id IN NUMBER, p_clave_nueva IN VARCHAR2) IS
    v_hash VARCHAR2(64);
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);
    validar_clave(p_clave_nueva);
    v_hash := hash(p_clave_nueva);

    -- Al restablecer la clave tambien se limpia cualquier bloqueo por intentos fallidos
    UPDATE empleado
       SET clave_hash = v_hash, intentos_fallidos = 0, bloqueado_hasta = NULL
     WHERE id_empleado = p_id;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20081, 'El empleado no existe.');
    END IF;
  END restablecer_clave;

  -- ------------------------------------------------------------------
  PROCEDURE desbloquear (p_id_empleado IN NUMBER, p_id IN NUMBER) IS
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    UPDATE empleado
       SET intentos_fallidos = 0, bloqueado_hasta = NULL
     WHERE id_empleado = p_id;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20081, 'El empleado no existe.');
    END IF;
    pkg_auditoria_int.registrar('EMPLEADO', p_id, 'UPDATE', 'bloqueo', 'bloqueada', 'desbloqueada por el administrador');
  END desbloquear;

  -- ------------------------------------------------------------------
  PROCEDURE cambiar_mi_clave (p_id_empleado IN NUMBER, p_clave_actual IN VARCHAR2, p_clave_nueva IN VARCHAR2) IS
    v_n            NUMBER;
    v_hash_actual  VARCHAR2(64);
    v_hash_nueva   VARCHAR2(64);
  BEGIN
    pkg_auditoria_int.fijar_actor(p_id_empleado);
    v_hash_actual := hash(p_clave_actual);

    SELECT COUNT(*) INTO v_n
      FROM empleado
     WHERE id_empleado = p_id_empleado
       AND estado = 'A'
       AND clave_hash = v_hash_actual;
    IF v_n = 0 THEN
      raise_application_error(-20080, 'La contraseña actual es incorrecta.');
    END IF;

    validar_clave(p_clave_nueva);
    IF p_clave_nueva = p_clave_actual THEN
      raise_application_error(-20073, 'La nueva contraseña debe ser distinta de la actual.');
    END IF;

    v_hash_nueva := hash(p_clave_nueva);
    UPDATE empleado SET clave_hash = v_hash_nueva WHERE id_empleado = p_id_empleado;
  END cambiar_mi_clave;

  -- ------------------------------------------------------------------
  PROCEDURE listar (p_id_empleado  IN  NUMBER,
                    p_texto        IN  VARCHAR2,
                    p_rol          IN  VARCHAR2,
                    p_solo_activos IN  VARCHAR2,
                    p_cursor       OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    OPEN p_cursor FOR
      SELECT e.id_empleado,
             e.dni,
             e.nombres,
             e.apellidos,
             e.telefono,
             e.usuario,
             e.rol,
             e.estado,
             CASE WHEN e.bloqueado_hasta IS NOT NULL AND e.bloqueado_hasta > CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS TIMESTAMP)
                  THEN 'S' ELSE 'N' END AS bloqueado
        FROM empleado e
       WHERE (NVL(p_solo_activos, 'N') <> 'S' OR e.estado = 'A')
         AND (p_rol IS NULL OR e.rol = UPPER(TRIM(p_rol)))
         AND (p_texto IS NULL
              OR UPPER(e.nombres || ' ' || e.apellidos) LIKE '%' || UPPER(TRIM(p_texto)) || '%'
              OR e.dni LIKE '%' || TRIM(p_texto) || '%'
              OR e.usuario LIKE '%' || LOWER(TRIM(p_texto)) || '%')
       ORDER BY e.apellidos, e.nombres;
  END listar;

END pkg_empleado;
/

-- =====================================================================
-- DATOS INICIALES
-- =====================================================================

INSERT INTO serie_comprobante (tipo, serie, ultimo_numero) VALUES ('BOLETA',  'B001', 0);
INSERT INTO serie_comprobante (tipo, serie, ultimo_numero) VALUES ('FACTURA', 'F001', 0);

-- Primer administrador (la clave se guarda como hash SHA-256)
DECLARE
  v_clave VARCHAR2(200) := '&&clave_admin';
  v_hash  VARCHAR2(64);
BEGIN
  IF v_clave = 'CAMBIAR' OR LENGTH(v_clave) < 6 THEN
    raise_application_error(-20910, 'Falta la contrasena del administrador (clave_admin).');
  END IF;

  SELECT RAWTOHEX(STANDARD_HASH(v_clave, 'SHA256')) INTO v_hash FROM dual;

  INSERT INTO empleado (dni, nombres, apellidos, usuario, clave_hash, rol)
  VALUES ('&&dni_admin', '&&nombres_admin', '&&apellidos_admin', '&&usuario_admin', v_hash, 'ADMIN');
END;
/

COMMIT;

-- =====================================================================
-- PERMISOS PARA EL USUARIO DE LA APLICACION (KEVIN_APP)
-- Solo puede ejecutar los paquetes; no ve las tablas.
-- =====================================================================
BEGIN
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_seguridad TO kevin_app';
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_categoria TO kevin_app';
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_producto  TO kevin_app';
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_cliente   TO kevin_app';
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_venta     TO kevin_app';
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_empleado  TO kevin_app';
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_auditoria TO kevin_app';   -- consulta; PKG_AUDITORIA_INT queda privado
  DBMS_OUTPUT.PUT_LINE('Permisos concedidos a KEVIN_APP.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1917 THEN
      DBMS_OUTPUT.PUT_LINE('AVISO: el usuario KEVIN_APP no existe; no se concedieron permisos. La aplicacion puede usar el usuario KEVIN directamente.');
    ELSE
      RAISE;
    END IF;
END;
/

UNDEFINE clave_admin

-- =====================================================================
-- VERIFICACION
-- Resultado esperado:  TABLE 12 / 12,  PACKAGE 8 / 8,  PACKAGE BODY 8 / 8
-- (columna "validos" igual a "total").  Si algo sale INVALID, ejecute  SHOW ERRORS
-- =====================================================================
SELECT object_type,
       COUNT(*) AS total,
       SUM(CASE WHEN status = 'VALID' THEN 1 ELSE 0 END) AS validos
  FROM user_objects
 WHERE object_type IN ('TABLE', 'PACKAGE', 'PACKAGE BODY')
 GROUP BY object_type
 ORDER BY object_type;

SELECT usuario, rol, estado FROM empleado;

PROMPT
PROMPT === Instalacion terminada. Si la tabla de arriba muestra todo VALID, el sistema esta listo. ===
