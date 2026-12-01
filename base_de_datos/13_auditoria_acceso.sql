-- =====================================================================
-- Comercial Kevin - Sistema de Ventas
-- 13_auditoria_acceso.sql
-- Auditoria de cambios y control de acceso (bloqueo por intentos fallidos)
-- Ejecutar con la conexion del usuario KEVIN usando F5.
--
-- ORDEN: despues de 02_tablas.sql y 03_datos.sql, y ANTES de volver a ejecutar
-- 04, 06, 08 y 10 (esos paquetes ya usan lo que se crea aqui).
-- Se puede ejecutar mas de una vez sin perder datos.
--
-- Que crea:
--   * Columnas INTENTOS_FALLIDOS y BLOQUEADO_HASTA en EMPLEADO.
--   * Tabla AUDITORIA: quien cambio que (valor anterior y nuevo), llenada por TRIGGERS.
--   * Tabla ACCESO_LOG: cada intento de inicio de sesion (exito o fallo).
--   * PKG_AUDITORIA_INT: uso interno (registrar, bloquear). NO se concede a KEVIN_APP.
--   * PKG_AUDITORIA: consulta de auditoria y accesos (solo ADMIN).
--
-- Detalle importante: el registro de los intentos fallidos usa una TRANSACCION
-- AUTONOMA. Si no, cuando el login falla, la aplicacion deshace (ROLLBACK) la
-- transaccion y se perderia el contador de intentos.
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
        fecha           TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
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
        fecha        TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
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
             bloqueado_hasta   = LOCALTIMESTAMP + NUMTODSINTERVAL(c_minutos_bloqueo, 'MINUTE')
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

-- Todo debe aparecer VALID. Si algo sale INVALID: SHOW ERRORS
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name IN ('PKG_AUDITORIA', 'PKG_AUDITORIA_INT', 'TRG_AUD_CATEGORIA', 'TRG_AUD_PRODUCTO',
                       'TRG_AUD_CLIENTE', 'TRG_AUD_EMPLEADO', 'TRG_AUD_VENTA')
 ORDER BY object_name, object_type;
