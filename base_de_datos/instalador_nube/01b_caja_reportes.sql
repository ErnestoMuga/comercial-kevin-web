-- =====================================================================
-- Comercial Kevin - Sistema de Ventas
-- 15_caja_reportes.sql   (VERSION FINAL: puntos de venta, caja fija y barrido diario)
-- Puntos de venta, cierre de caja (PKG_PUNTO_VENTA, PKG_CAJA) y reportes (PKG_REPORTE)
-- Ejecutar con la conexion del usuario KEVIN usando F5.
-- ORDEN: despues de 13_auditoria_acceso.sql y ANTES de 08_paquete_venta.sql.
-- Se puede repetir sin perder datos y tambien actualiza la version anterior de este script.
--
-- REGLAS
--   * El administrador fija cuantos PUNTOS DE VENTA hay (por defecto 1: "Caja 1").
--     Si hay mas de uno, el login pregunta en cual se trabaja.
--   * Cada punto de venta tiene UNA caja. Para VENDER hay que tener la caja abierta;
--     todo lo demas se puede hacer sin caja.
--   * La caja se abre con un monto FIJO (CONFIGURACION.FONDO_CAJA = S/ 100.00) para vueltos.
--     Si el mismo dia otro vendedor abre despues, la caja arranca con el efectivo con que
--     cerro el anterior.
--   * Al cerrar: efectivo esperado = monto de apertura + ventas en EFECTIVO.
--     Con diferencia, la observacion es obligatoria.
--   * No se puede cerrar sesion con la caja abierta (lo exige la aplicacion).
--   * A las 23:59 un job (DBMS_SCHEDULER) VACIA la caja: el excedente sobre el fondo se
--     registra como RETIRO en CIERRE_DIA y la caja queda con el fondo fijo para el dia siguiente.
--     Si el job no pudo correr (servidor apagado, sin permiso), el mismo barrido se aplica
--     al abrir la primera caja de un dia nuevo, asi que nunca se pierde.
--   * Una caja abierta a las 23:59 no se barre: se barre cuando se cierre y haya pasado el dia.
--   * Un ADMIN puede forzar el cierre de una caja que quedo abierta (cierre forzado).
--
-- Para activar el job de las 23:59, el usuario ADMIN debe ejecutar una sola vez:
--      GRANT CREATE JOB TO kevin;
-- y luego volver a ejecutar este script.
-- =====================================================================

SET SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- 1) Tablas PUNTO_VENTA y CONFIGURACION
-- ---------------------------------------------------------------------
DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'PUNTO_VENTA';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE '
      CREATE TABLE punto_venta (
        id_punto_venta  NUMBER GENERATED ALWAYS AS IDENTITY,
        nombre          VARCHAR2(40) NOT NULL,
        estado          CHAR(1)      DEFAULT ''A'' NOT NULL,
        CONSTRAINT pk_punto_venta        PRIMARY KEY (id_punto_venta),
        CONSTRAINT uq_punto_venta_nombre UNIQUE (nombre),
        CONSTRAINT ck_punto_venta_estado CHECK (estado IN (''A'',''I''))
      )';
  END IF;

  SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'CONFIGURACION';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE '
      CREATE TABLE configuracion (
        clave        VARCHAR2(30)  NOT NULL,
        valor        VARCHAR2(100) NOT NULL,
        descripcion  VARCHAR2(200),
        CONSTRAINT pk_configuracion PRIMARY KEY (clave)
      )';
  END IF;

  EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM punto_venta' INTO v_n;
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE 'INSERT INTO punto_venta (nombre) VALUES (''Caja 1'')';
  END IF;

  EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM configuracion WHERE clave = ''FONDO_CAJA''' INTO v_n;
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE 'INSERT INTO configuracion (clave, valor, descripcion) VALUES (''FONDO_CAJA'', ''100'', ''Efectivo fijo con que arranca cada caja (para vueltos)'')';
  END IF;
  COMMIT;
END;
/

-- ---------------------------------------------------------------------
-- 2) Tabla CAJA (una caja por punto de venta y turno)
-- ---------------------------------------------------------------------
DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'CAJA';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE '
      CREATE TABLE caja (
        id_caja              NUMBER GENERATED ALWAYS AS IDENTITY,
        id_empleado          NUMBER        NOT NULL,
        id_punto_venta       NUMBER        NOT NULL,
        fecha_apertura       TIMESTAMP     DEFAULT CAST(SYSTIMESTAMP AT TIME ZONE ''America/Lima'' AS TIMESTAMP) NOT NULL,
        monto_inicial        NUMBER(12,2)  NOT NULL,
        fecha_cierre         TIMESTAMP,
        num_ventas           NUMBER(6),
        total_efectivo       NUMBER(12,2),
        total_tarjeta        NUMBER(12,2),
        total_yape_plin      NUMBER(12,2),
        total_transferencia  NUMBER(12,2),
        efectivo_esperado    NUMBER(12,2),
        efectivo_contado     NUMBER(12,2),
        diferencia           NUMBER(12,2),
        observacion          VARCHAR2(200),
        estado               VARCHAR2(10)  DEFAULT ''ABIERTA'' NOT NULL,
        CONSTRAINT pk_caja          PRIMARY KEY (id_caja),
        CONSTRAINT fk_caja_empleado FOREIGN KEY (id_empleado)    REFERENCES empleado (id_empleado),
        CONSTRAINT fk_caja_pv       FOREIGN KEY (id_punto_venta) REFERENCES punto_venta (id_punto_venta),
        CONSTRAINT ck_caja_estado   CHECK (estado IN (''ABIERTA'',''CERRADA'')),
        CONSTRAINT ck_caja_inicial  CHECK (monto_inicial >= 0),
        CONSTRAINT ck_caja_cierre   CHECK (
             (estado = ''ABIERTA'' AND fecha_cierre IS NULL)
          OR (estado = ''CERRADA'' AND fecha_cierre IS NOT NULL AND efectivo_contado IS NOT NULL))
      )';
    EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uq_caja_abierta ON caja (CASE WHEN estado = ''ABIERTA'' THEN id_empleado END)';
    EXECUTE IMMEDIATE 'CREATE INDEX ix_caja_empleado ON caja (id_empleado, fecha_apertura)';
  ELSE
    -- Tabla de la version anterior: agregar el punto de venta
    SELECT COUNT(*) INTO v_n FROM user_tab_columns WHERE table_name = 'CAJA' AND column_name = 'ID_PUNTO_VENTA';
    IF v_n = 0 THEN
      EXECUTE IMMEDIATE 'ALTER TABLE caja ADD (id_punto_venta NUMBER)';
      EXECUTE IMMEDIATE 'UPDATE caja SET id_punto_venta = (SELECT MIN(id_punto_venta) FROM punto_venta)';
      EXECUTE IMMEDIATE 'ALTER TABLE caja MODIFY (id_punto_venta NOT NULL)';
      EXECUTE IMMEDIATE 'ALTER TABLE caja ADD CONSTRAINT fk_caja_pv FOREIGN KEY (id_punto_venta) REFERENCES punto_venta (id_punto_venta)';
    END IF;
  END IF;

  -- Una sola caja ABIERTA por punto de venta
  SELECT COUNT(*) INTO v_n FROM user_indexes WHERE index_name = 'UQ_CAJA_ABIERTA_PV';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uq_caja_abierta_pv ON caja (CASE WHEN estado = ''ABIERTA'' THEN id_punto_venta END)';
  END IF;
  COMMIT;
END;
/

-- ---------------------------------------------------------------------
-- 3) Tabla CIERRE_DIA (barrido diario: lo que se retira de cada caja)
-- ---------------------------------------------------------------------
DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'CIERRE_DIA';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE '
      CREATE TABLE cierre_dia (
        id_cierre_dia   NUMBER GENERATED ALWAYS AS IDENTITY,
        id_punto_venta  NUMBER        NOT NULL,
        fecha_proceso   TIMESTAMP     DEFAULT CAST(SYSTIMESTAMP AT TIME ZONE ''America/Lima'' AS TIMESTAMP) NOT NULL,
        saldo_antes     NUMBER(12,2)  NOT NULL,
        retiro          NUMBER(12,2)  NOT NULL,
        reposicion      NUMBER(12,2)  DEFAULT 0 NOT NULL,
        fondo_dejado    NUMBER(12,2)  NOT NULL,
        origen          VARCHAR2(12)  NOT NULL,
        CONSTRAINT pk_cierre_dia        PRIMARY KEY (id_cierre_dia),
        CONSTRAINT fk_cierre_dia_pv     FOREIGN KEY (id_punto_venta) REFERENCES punto_venta (id_punto_venta),
        CONSTRAINT ck_cierre_dia_origen CHECK (origen IN (''AUTOMATICO'',''APERTURA'')),
        CONSTRAINT ck_cierre_dia_montos CHECK (retiro >= 0 AND reposicion >= 0)
      )';
    EXECUTE IMMEDIATE 'CREATE INDEX ix_cierre_dia_pv ON cierre_dia (id_punto_venta, fecha_proceso)';
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 4) La venta recuerda en que caja se hizo
-- ---------------------------------------------------------------------
DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM user_tab_columns WHERE table_name = 'VENTA' AND column_name = 'ID_CAJA';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE 'ALTER TABLE venta ADD (id_caja NUMBER)';
    EXECUTE IMMEDIATE 'ALTER TABLE venta ADD CONSTRAINT fk_venta_caja FOREIGN KEY (id_caja) REFERENCES caja (id_caja)';
    EXECUTE IMMEDIATE 'CREATE INDEX ix_venta_caja ON venta (id_caja)';
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 5) PKG_PUNTO_VENTA
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_punto_venta AS

  -- Puntos de venta activos. SIN sesion: lo usa la pantalla de login para preguntar donde se trabaja.
  PROCEDURE listar_activos (p_cursor OUT SYS_REFCURSOR);

  -- Todos los puntos de venta con su caja abierta (si la hay). Solo ADMIN.
  PROCEDURE listar (p_id_empleado IN NUMBER, p_cursor OUT SYS_REFCURSOR);

  -- El ADMIN fija cuantos puntos de venta hay (1 a 20). Crea "Caja N" o desactiva los ultimos.
  PROCEDURE fijar_cantidad (p_id_empleado IN NUMBER, p_cantidad IN NUMBER);

  PROCEDURE renombrar (p_id_empleado IN NUMBER, p_id IN NUMBER, p_nombre IN VARCHAR2);

  -- Fondo fijo de cada caja (por defecto 100)
  PROCEDURE obtener_fondo (p_monto OUT NUMBER);
  PROCEDURE fijar_fondo (p_id_empleado IN NUMBER, p_monto IN NUMBER);
END pkg_punto_venta;
/

CREATE OR REPLACE PACKAGE BODY pkg_punto_venta AS

  PROCEDURE listar_activos (p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT id_punto_venta, nombre
        FROM punto_venta
       WHERE estado = 'A'
       ORDER BY id_punto_venta;
  END listar_activos;

  PROCEDURE listar (p_id_empleado IN NUMBER, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);
    OPEN p_cursor FOR
      SELECT p.id_punto_venta,
             p.nombre,
             p.estado,
             c.id_caja                          AS id_caja_abierta,
             e.nombres || ' ' || e.apellidos    AS cajero,
             c.fecha_apertura
        FROM punto_venta p
        LEFT JOIN caja c     ON c.id_punto_venta = p.id_punto_venta AND c.estado = 'ABIERTA'
        LEFT JOIN empleado e ON e.id_empleado    = c.id_empleado
       ORDER BY p.id_punto_venta;
  END listar;

  PROCEDURE fijar_cantidad (p_id_empleado IN NUMBER, p_cantidad IN NUMBER) IS
    v_act   NUMBER;
    v_n     NUMBER;
    v_k     NUMBER;
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);
    IF p_cantidad IS NULL OR p_cantidad < 1 OR p_cantidad > 20 OR p_cantidad <> TRUNC(p_cantidad) THEN
      raise_application_error(-20100, 'La cantidad de puntos de venta debe ser un número entero entre 1 y 20.');
    END IF;

    SELECT COUNT(*) INTO v_act FROM punto_venta WHERE estado = 'A';

    IF v_act < p_cantidad THEN
      FOR r IN (SELECT id_punto_venta FROM punto_venta WHERE estado = 'I' ORDER BY id_punto_venta) LOOP
        EXIT WHEN v_act >= p_cantidad;
        UPDATE punto_venta SET estado = 'A' WHERE id_punto_venta = r.id_punto_venta;
        v_act := v_act + 1;
      END LOOP;
      WHILE v_act < p_cantidad LOOP
        v_k := 0;
        LOOP
          v_k := v_k + 1;
          SELECT COUNT(*) INTO v_n FROM punto_venta WHERE nombre = 'Caja ' || v_k;
          EXIT WHEN v_n = 0;
        END LOOP;
        INSERT INTO punto_venta (nombre) VALUES ('Caja ' || v_k);
        v_act := v_act + 1;
      END LOOP;
    ELSIF v_act > p_cantidad THEN
      FOR r IN (SELECT id_punto_venta, nombre FROM punto_venta WHERE estado = 'A' ORDER BY id_punto_venta DESC) LOOP
        EXIT WHEN v_act <= p_cantidad;
        SELECT COUNT(*) INTO v_n FROM caja WHERE id_punto_venta = r.id_punto_venta AND estado = 'ABIERTA';
        IF v_n > 0 THEN
          raise_application_error(-20101, 'No se puede reducir: "' || r.nombre || '" tiene la caja abierta. Ciérrala primero.');
        END IF;
        UPDATE punto_venta SET estado = 'I' WHERE id_punto_venta = r.id_punto_venta;
        v_act := v_act - 1;
      END LOOP;
    END IF;
  END fijar_cantidad;

  PROCEDURE renombrar (p_id_empleado IN NUMBER, p_id IN NUMBER, p_nombre IN VARCHAR2) IS
    v_nombre VARCHAR2(40) := SUBSTR(TRIM(p_nombre), 1, 40);
    v_n      NUMBER;
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);
    IF v_nombre IS NULL THEN
      raise_application_error(-20100, 'Escribe el nombre del punto de venta.');
    END IF;
    SELECT COUNT(*) INTO v_n FROM punto_venta WHERE UPPER(nombre) = UPPER(v_nombre) AND id_punto_venta <> p_id;
    IF v_n > 0 THEN
      raise_application_error(-20100, 'Ya existe un punto de venta con ese nombre.');
    END IF;
    UPDATE punto_venta SET nombre = v_nombre WHERE id_punto_venta = p_id;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20100, 'El punto de venta no existe.');
    END IF;
  END renombrar;

  PROCEDURE obtener_fondo (p_monto OUT NUMBER) IS
  BEGIN
    BEGIN
      SELECT TO_NUMBER(valor, '999999990.99', 'NLS_NUMERIC_CHARACTERS=''.,''')
        INTO p_monto
        FROM configuracion WHERE clave = 'FONDO_CAJA';
    EXCEPTION
      WHEN NO_DATA_FOUND THEN p_monto := 100;
    END;
  END obtener_fondo;

  PROCEDURE fijar_fondo (p_id_empleado IN NUMBER, p_monto IN NUMBER) IS
    v_txt VARCHAR2(20);
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);
    IF p_monto IS NULL OR p_monto < 0 OR p_monto > 10000 THEN
      raise_application_error(-20100, 'El fondo de caja debe estar entre 0 y 10,000 soles.');
    END IF;
    SELECT TO_CHAR(ROUND(p_monto, 2), 'FM9999990.00', 'NLS_NUMERIC_CHARACTERS=''.,''') INTO v_txt FROM dual;
    UPDATE configuracion SET valor = v_txt WHERE clave = 'FONDO_CAJA';
    IF SQL%ROWCOUNT = 0 THEN
      INSERT INTO configuracion (clave, valor, descripcion)
      VALUES ('FONDO_CAJA', v_txt, 'Efectivo fijo con que arranca cada caja (para vueltos)');
    END IF;
  END fijar_fondo;

END pkg_punto_venta;
/

-- ---------------------------------------------------------------------
-- 6) PKG_CAJA
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_caja AS

  -- Monto con que se abriria hoy la caja de un punto de venta (fondo fijo o saldo del turno anterior)
  PROCEDURE proxima_apertura (p_id_punto_venta IN NUMBER, p_monto OUT NUMBER);

  -- Abre la caja del punto de venta. El monto lo decide el sistema. Una caja por punto de venta.
  PROCEDURE abrir (p_id_empleado IN NUMBER, p_id_punto_venta IN NUMBER, p_id OUT NUMBER);

  -- Caja abierta de un punto de venta con totales EN VIVO (0 filas si esta cerrada)
  PROCEDURE actual (p_id_empleado IN NUMBER, p_id_punto_venta IN NUMBER, p_cursor OUT SYS_REFCURSOR);

  -- Id de la caja abierta del empleado (en el punto de venta indicado, o en cualquiera si es NULL).
  -- p_id_caja = NULL si no tiene ninguna. Sirve para permitir vender y para el cierre de sesion.
  PROCEDURE abierta_de (p_id_empleado    IN  NUMBER,
                        p_id_punto_venta IN  NUMBER,
                        p_id_caja        OUT NUMBER,
                        p_punto_venta    OUT VARCHAR2);

  -- Cierra la caja abierta del empleado. Con diferencia, la observacion es obligatoria.
  PROCEDURE cerrar (p_id_empleado      IN  NUMBER,
                    p_efectivo_contado IN  NUMBER,
                    p_observacion      IN  VARCHAR2,
                    p_id               OUT NUMBER);

  -- Solo ADMIN: cierra una caja que quedo abierta (observacion obligatoria)
  PROCEDURE cerrar_forzado (p_id_empleado      IN  NUMBER,
                            p_id_caja          IN  NUMBER,
                            p_efectivo_contado IN  NUMBER,
                            p_observacion      IN  VARCHAR2,
                            p_id               OUT NUMBER);

  PROCEDURE obtener (p_id_empleado IN NUMBER, p_id IN NUMBER, p_cursor OUT SYS_REFCURSOR);

  PROCEDURE listar (p_id_empleado IN  NUMBER,
                    p_desde       IN  DATE,
                    p_hasta       IN  DATE,
                    p_cursor      OUT SYS_REFCURSOR);

  -- Solo ADMIN: retiros del barrido diario
  PROCEDURE listar_retiros (p_id_empleado IN  NUMBER,
                            p_desde       IN  DATE,
                            p_hasta       IN  DATE,
                            p_cursor      OUT SYS_REFCURSOR);

  -- Lo ejecuta el job de las 23:59 (no hace COMMIT: el job lo hace)
  PROCEDURE barrido_diario;
END pkg_caja;
/

CREATE OR REPLACE PACKAGE BODY pkg_caja AS

  PROCEDURE exigir_empleado (p_id_empleado NUMBER) IS
    v_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n
      FROM empleado
     WHERE id_empleado = p_id_empleado AND estado = 'A';
    IF v_n = 0 THEN
      raise_application_error(-20012, 'Empleado no válido o inactivo.');
    END IF;
    pkg_auditoria_int.fijar_actor(p_id_empleado);
  END exigir_empleado;

  FUNCTION fondo RETURN NUMBER IS
    v_monto NUMBER;
  BEGIN
    pkg_punto_venta.obtener_fondo(v_monto);
    RETURN v_monto;
  END fondo;

  -- Ultima caja cerrada del punto de venta y si ya fue barrida
  PROCEDURE ultimo (p_pv      IN  NUMBER,
                    p_hay     OUT BOOLEAN,
                    p_contado OUT NUMBER,
                    p_cierre  OUT TIMESTAMP,
                    p_barrida OUT BOOLEAN) IS
    v_n NUMBER;
  BEGIN
    p_hay     := FALSE;
    p_barrida := FALSE;
    BEGIN
      SELECT efectivo_contado, fecha_cierre
        INTO p_contado, p_cierre
        FROM (SELECT efectivo_contado, fecha_cierre
                FROM caja
               WHERE id_punto_venta = p_pv AND estado = 'CERRADA'
               ORDER BY fecha_cierre DESC)
       WHERE ROWNUM = 1;
      p_hay := TRUE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RETURN;
    END;
    SELECT COUNT(*) INTO v_n
      FROM cierre_dia
     WHERE id_punto_venta = p_pv AND fecha_proceso >= p_cierre;
    p_barrida := (v_n > 0);
  END ultimo;

  PROCEDURE proxima_apertura (p_id_punto_venta IN NUMBER, p_monto OUT NUMBER) IS
    v_fondo   NUMBER := fondo;
    v_hay     BOOLEAN;
    v_barrida BOOLEAN;
    v_contado NUMBER;
    v_cierre  TIMESTAMP;
  BEGIN
    ultimo(p_id_punto_venta, v_hay, v_contado, v_cierre, v_barrida);
    IF NOT v_hay OR v_barrida OR TRUNC(v_cierre) < TRUNC(CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS DATE)) THEN
      p_monto := v_fondo;                -- primer turno, o ya paso el barrido del dia
    ELSE
      p_monto := v_contado;              -- mismo dia: sigue con lo que dejo el vendedor anterior
    END IF;
  END proxima_apertura;

  -- Vacia la caja: el excedente sobre el fondo se registra como retiro
  PROCEDURE barrer (p_pv IN NUMBER, p_forzar IN BOOLEAN) IS
    v_n       NUMBER;
    v_fondo   NUMBER := fondo;
    v_hay     BOOLEAN;
    v_barrida BOOLEAN;
    v_contado NUMBER;
    v_cierre  TIMESTAMP;
    v_origen  VARCHAR2(12);
  BEGIN
    SELECT COUNT(*) INTO v_n FROM caja WHERE id_punto_venta = p_pv AND estado = 'ABIERTA';
    IF v_n > 0 THEN
      RETURN;                            -- no se barre una caja en uso
    END IF;
    ultimo(p_pv, v_hay, v_contado, v_cierre, v_barrida);
    IF NOT v_hay OR v_barrida THEN
      RETURN;
    END IF;
    IF p_forzar OR TRUNC(v_cierre) < TRUNC(CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS DATE)) THEN
      IF p_forzar THEN v_origen := 'AUTOMATICO'; ELSE v_origen := 'APERTURA'; END IF;
      INSERT INTO cierre_dia (id_punto_venta, saldo_antes, retiro, reposicion, fondo_dejado, origen)
      VALUES (p_pv, v_contado, GREATEST(v_contado - v_fondo, 0), GREATEST(v_fondo - v_contado, 0),
              v_fondo, v_origen);
    END IF;
  END barrer;

  PROCEDURE barrido_diario IS
  BEGIN
    FOR r IN (SELECT id_punto_venta FROM punto_venta WHERE estado = 'A') LOOP
      barrer(r.id_punto_venta, TRUE);
    END LOOP;
  END barrido_diario;

  -- Ventas finalizadas y no anuladas de ESA caja, por medio de pago
  PROCEDURE totales (p_id_caja IN  NUMBER,
                     p_n       OUT NUMBER,
                     p_efec    OUT NUMBER,
                     p_tarj    OUT NUMBER,
                     p_yape    OUT NUMBER,
                     p_transf  OUT NUMBER) IS
  BEGIN
    SELECT COUNT(v.id_venta),
           NVL(SUM(CASE WHEN pg.medio_pago = 'EFECTIVO'      THEN v.total END), 0),
           NVL(SUM(CASE WHEN pg.medio_pago = 'TARJETA'       THEN v.total END), 0),
           NVL(SUM(CASE WHEN pg.medio_pago = 'YAPE_PLIN'     THEN v.total END), 0),
           NVL(SUM(CASE WHEN pg.medio_pago = 'TRANSFERENCIA' THEN v.total END), 0)
      INTO p_n, p_efec, p_tarj, p_yape, p_transf
      FROM venta v
      JOIN pago pg ON pg.id_venta = v.id_venta
     WHERE v.id_caja = p_id_caja
       AND v.estado  = 'EMITIDA';
  END totales;

  -- ------------------------------------------------------------------
  PROCEDURE abrir (p_id_empleado IN NUMBER, p_id_punto_venta IN NUMBER, p_id OUT NUMBER) IS
    v_nombre   punto_venta.nombre%TYPE;
    v_estado   punto_venta.estado%TYPE;
    v_otro     VARCHAR2(200);
    v_monto    NUMBER;
  BEGIN
    exigir_empleado(p_id_empleado);

    -- Bloquea el punto de venta para que dos personas no abran a la vez
    BEGIN
      SELECT nombre, estado INTO v_nombre, v_estado
        FROM punto_venta WHERE id_punto_venta = p_id_punto_venta FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20098, 'El punto de venta no existe.');
    END;
    IF v_estado <> 'A' THEN
      raise_application_error(-20098, 'El punto de venta "' || v_nombre || '" está desactivado.');
    END IF;

    -- El empleado no puede tener otra caja abierta
    BEGIN
      SELECT p.nombre INTO v_otro
        FROM caja c JOIN punto_venta p ON p.id_punto_venta = c.id_punto_venta
       WHERE c.id_empleado = p_id_empleado AND c.estado = 'ABIERTA';
      raise_application_error(-20090, 'Ya tienes una caja abierta en "' || v_otro || '". Ciérrala antes de abrir otra.');
    EXCEPTION
      WHEN NO_DATA_FOUND THEN NULL;
    END;

    -- El punto de venta no puede tener otra caja abierta
    BEGIN
      SELECT e.nombres || ' ' || e.apellidos INTO v_otro
        FROM caja c JOIN empleado e ON e.id_empleado = c.id_empleado
       WHERE c.id_punto_venta = p_id_punto_venta AND c.estado = 'ABIERTA';
      raise_application_error(-20096, 'La caja de "' || v_nombre || '" ya está abierta por ' || v_otro || '.');
    EXCEPTION
      WHEN NO_DATA_FOUND THEN NULL;
    END;

    barrer(p_id_punto_venta, FALSE);                 -- si empieza un dia nuevo, primero se vacia la caja
    proxima_apertura(p_id_punto_venta, v_monto);

    INSERT INTO caja (id_empleado, id_punto_venta, monto_inicial)
    VALUES (p_id_empleado, p_id_punto_venta, v_monto)
    RETURNING id_caja INTO p_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      raise_application_error(-20096, 'La caja de este punto de venta ya está abierta.');
  END abrir;

  -- ------------------------------------------------------------------
  PROCEDURE abierta_de (p_id_empleado    IN  NUMBER,
                        p_id_punto_venta IN  NUMBER,
                        p_id_caja        OUT NUMBER,
                        p_punto_venta    OUT VARCHAR2) IS
  BEGIN
    p_id_caja     := NULL;
    p_punto_venta := NULL;
    BEGIN
      SELECT c.id_caja, p.nombre INTO p_id_caja, p_punto_venta
        FROM caja c JOIN punto_venta p ON p.id_punto_venta = c.id_punto_venta
       WHERE c.id_empleado = p_id_empleado
         AND c.estado = 'ABIERTA'
         AND (p_id_punto_venta IS NULL OR c.id_punto_venta = p_id_punto_venta);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN NULL;
    END;
  END abierta_de;

  -- ------------------------------------------------------------------
  PROCEDURE actual (p_id_empleado IN NUMBER, p_id_punto_venta IN NUMBER, p_cursor OUT SYS_REFCURSOR) IS
    v_caja   caja%ROWTYPE;
    v_cajero VARCHAR2(200);
    v_pv     punto_venta.nombre%TYPE;
    v_mia    VARCHAR2(1);
    v_n      NUMBER;
    v_ef     NUMBER;
    v_ta     NUMBER;
    v_yp     NUMBER;
    v_tr     NUMBER;
  BEGIN
    exigir_empleado(p_id_empleado);

    BEGIN
      SELECT * INTO v_caja
        FROM caja WHERE id_punto_venta = p_id_punto_venta AND estado = 'ABIERTA';
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        OPEN p_cursor FOR SELECT * FROM caja WHERE 1 = 0;
        RETURN;
    END;

    SELECT nombres || ' ' || apellidos INTO v_cajero FROM empleado WHERE id_empleado = v_caja.id_empleado;
    SELECT nombre INTO v_pv FROM punto_venta WHERE id_punto_venta = v_caja.id_punto_venta;
    IF v_caja.id_empleado = p_id_empleado THEN v_mia := 'S'; ELSE v_mia := 'N'; END IF;

    totales(v_caja.id_caja, v_n, v_ef, v_ta, v_yp, v_tr);

    OPEN p_cursor FOR
      SELECT v_caja.id_caja                         AS id_caja,
             v_caja.id_empleado                     AS id_empleado,
             v_cajero                               AS cajero,
             v_mia                                  AS es_mia,
             v_pv                                   AS punto_venta,
             v_caja.fecha_apertura                  AS fecha_apertura,
             v_caja.monto_inicial                   AS monto_inicial,
             v_n                                    AS num_ventas,
             v_ef                                   AS total_efectivo,
             v_ta                                   AS total_tarjeta,
             v_yp                                   AS total_yape_plin,
             v_tr                                   AS total_transferencia,
             v_caja.monto_inicial + v_ef            AS efectivo_esperado,
             v_ef + v_ta + v_yp + v_tr              AS total_ventas
        FROM dual;
  END actual;

  -- ------------------------------------------------------------------
  PROCEDURE cerrar_caja (p_id_caja IN NUMBER, p_contado IN NUMBER, p_obs IN VARCHAR2) IS
    v_caja      caja%ROWTYPE;
    v_n         NUMBER;
    v_ef        NUMBER;
    v_ta        NUMBER;
    v_yp        NUMBER;
    v_tr        NUMBER;
    v_esperado  NUMBER;
    v_contado   NUMBER;
    v_dif       NUMBER;
    v_obs       VARCHAR2(200) := SUBSTR(TRIM(p_obs), 1, 200);
  BEGIN
    IF p_contado IS NULL OR p_contado < 0 OR p_contado > 10000000 THEN
      raise_application_error(-20092, 'Ingresa el efectivo contado (0 o más).');
    END IF;
    v_contado := ROUND(p_contado, 2);

    BEGIN
      SELECT * INTO v_caja FROM caja WHERE id_caja = p_id_caja AND estado = 'ABIERTA' FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20091, 'No hay una caja abierta para cerrar.');
    END;

    totales(v_caja.id_caja, v_n, v_ef, v_ta, v_yp, v_tr);
    v_esperado := v_caja.monto_inicial + v_ef;
    v_dif      := v_contado - v_esperado;

    IF v_dif <> 0 AND v_obs IS NULL THEN
      raise_application_error(-20093, 'Hay una diferencia de S/ '
        || TO_CHAR(v_dif, 'FM999999990.00', 'NLS_NUMERIC_CHARACTERS=''.,''')
        || ' entre lo esperado y lo contado. Escribe una observación para cerrar.');
    END IF;

    UPDATE caja
       SET fecha_cierre        = CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS TIMESTAMP),
           num_ventas          = v_n,
           total_efectivo      = v_ef,
           total_tarjeta       = v_ta,
           total_yape_plin     = v_yp,
           total_transferencia = v_tr,
           efectivo_esperado   = v_esperado,
           efectivo_contado    = v_contado,
           diferencia          = v_dif,
           observacion         = v_obs,
           estado              = 'CERRADA'
     WHERE id_caja = v_caja.id_caja;
  END cerrar_caja;

  PROCEDURE cerrar (p_id_empleado      IN  NUMBER,
                    p_efectivo_contado IN  NUMBER,
                    p_observacion      IN  VARCHAR2,
                    p_id               OUT NUMBER) IS
  BEGIN
    exigir_empleado(p_id_empleado);
    BEGIN
      SELECT id_caja INTO p_id FROM caja WHERE id_empleado = p_id_empleado AND estado = 'ABIERTA';
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20091, 'No tienes una caja abierta.');
    END;
    cerrar_caja(p_id, p_efectivo_contado, p_observacion);
  END cerrar;

  PROCEDURE cerrar_forzado (p_id_empleado      IN  NUMBER,
                            p_id_caja          IN  NUMBER,
                            p_efectivo_contado IN  NUMBER,
                            p_observacion      IN  VARCHAR2,
                            p_id               OUT NUMBER) IS
  BEGIN
    exigir_empleado(p_id_empleado);
    pkg_seguridad.exigir_admin(p_id_empleado);
    IF TRIM(p_observacion) IS NULL THEN
      raise_application_error(-20097, 'Escribe el motivo del cierre forzado.');
    END IF;
    cerrar_caja(p_id_caja, p_efectivo_contado, 'Cierre por administrador: ' || SUBSTR(TRIM(p_observacion), 1, 170));
    p_id := p_id_caja;
  END cerrar_forzado;

  -- ------------------------------------------------------------------
  PROCEDURE obtener (p_id_empleado IN NUMBER, p_id IN NUMBER, p_cursor OUT SYS_REFCURSOR) IS
    v_rol  empleado.rol%TYPE;
    v_dueno caja.id_empleado%TYPE;
  BEGIN
    exigir_empleado(p_id_empleado);
    SELECT rol INTO v_rol FROM empleado WHERE id_empleado = p_id_empleado;

    BEGIN
      SELECT id_empleado INTO v_dueno FROM caja WHERE id_caja = p_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20094, 'La caja no existe.');
    END;
    IF v_rol <> 'ADMIN' AND v_dueno <> p_id_empleado THEN
      raise_application_error(-20012, 'No tiene permiso para ver la caja de otro empleado.');
    END IF;

    OPEN p_cursor FOR
      SELECT c.id_caja, c.fecha_apertura, c.fecha_cierre, c.monto_inicial,
             c.num_ventas, c.total_efectivo, c.total_tarjeta, c.total_yape_plin, c.total_transferencia,
             c.efectivo_esperado, c.efectivo_contado, c.diferencia, c.observacion, c.estado,
             e.nombres || ' ' || e.apellidos AS cajero,
             p.nombre                        AS punto_venta
        FROM caja c
        JOIN empleado e    ON e.id_empleado = c.id_empleado
        JOIN punto_venta p ON p.id_punto_venta = c.id_punto_venta
       WHERE c.id_caja = p_id;
  END obtener;

  -- ------------------------------------------------------------------
  PROCEDURE listar (p_id_empleado IN  NUMBER,
                    p_desde       IN  DATE,
                    p_hasta       IN  DATE,
                    p_cursor      OUT SYS_REFCURSOR) IS
    v_rol empleado.rol%TYPE;
  BEGIN
    exigir_empleado(p_id_empleado);
    SELECT rol INTO v_rol FROM empleado WHERE id_empleado = p_id_empleado;

    OPEN p_cursor FOR
      SELECT c.id_caja, c.fecha_apertura, c.fecha_cierre, c.monto_inicial,
             c.num_ventas, c.total_efectivo, c.total_tarjeta, c.total_yape_plin, c.total_transferencia,
             c.efectivo_esperado, c.efectivo_contado, c.diferencia, c.observacion, c.estado,
             e.nombres || ' ' || e.apellidos AS cajero,
             p.nombre                        AS punto_venta
        FROM caja c
        JOIN empleado e    ON e.id_empleado = c.id_empleado
        JOIN punto_venta p ON p.id_punto_venta = c.id_punto_venta
       WHERE (p_desde IS NULL OR c.fecha_apertura >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR c.fecha_apertura <  TRUNC(p_hasta) + 1)
         AND (v_rol = 'ADMIN' OR c.id_empleado = p_id_empleado)
       ORDER BY c.fecha_apertura DESC;
  END listar;

  -- ------------------------------------------------------------------
  PROCEDURE listar_retiros (p_id_empleado IN  NUMBER,
                            p_desde       IN  DATE,
                            p_hasta       IN  DATE,
                            p_cursor      OUT SYS_REFCURSOR) IS
  BEGIN
    exigir_empleado(p_id_empleado);
    pkg_seguridad.exigir_admin(p_id_empleado);
    OPEN p_cursor FOR
      SELECT d.id_cierre_dia, d.fecha_proceso, p.nombre AS punto_venta,
             d.saldo_antes, d.retiro, d.reposicion, d.fondo_dejado, d.origen
        FROM cierre_dia d
        JOIN punto_venta p ON p.id_punto_venta = d.id_punto_venta
       WHERE (p_desde IS NULL OR d.fecha_proceso >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR d.fecha_proceso <  TRUNC(p_hasta) + 1)
       ORDER BY d.fecha_proceso DESC;
  END listar_retiros;

END pkg_caja;
/

-- ---------------------------------------------------------------------
-- 7) Job de las 23:59 que vacia las cajas (requiere GRANT CREATE JOB TO kevin)
-- ---------------------------------------------------------------------
DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM user_scheduler_jobs WHERE job_name = 'JOB_BARRIDO_CAJA';
  IF v_n > 0 THEN
    DBMS_SCHEDULER.DROP_JOB('JOB_BARRIDO_CAJA', TRUE);
  END IF;
  DBMS_SCHEDULER.CREATE_JOB(
    job_name        => 'JOB_BARRIDO_CAJA',
    job_type        => 'PLSQL_BLOCK',
    job_action      => 'BEGIN pkg_caja.barrido_diario; COMMIT; END;',
    start_date      => SYSTIMESTAMP AT TIME ZONE 'America/Lima',
    repeat_interval => 'FREQ=DAILY;BYHOUR=23;BYMINUTE=59;BYSECOND=0',
    enabled         => TRUE,
    comments        => 'Comercial Kevin: vacia las cajas a las 23:59 y deja el fondo fijo');
  DBMS_OUTPUT.PUT_LINE('Job JOB_BARRIDO_CAJA creado (diario 23:59).');
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('AVISO: no se pudo crear el job de las 23:59 (' || SQLERRM || ').');
    DBMS_OUTPUT.PUT_LINE('       Ejecute como ADMIN:  GRANT CREATE JOB TO kevin;  y repita este script.');
    DBMS_OUTPUT.PUT_LINE('       Mientras tanto, el barrido se aplica solo al abrir la primera caja de cada dia.');
END;
/

-- ---------------------------------------------------------------------
-- 8) PKG_REPORTE (solo ADMIN)
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_reporte AS
  -- En todos: p_desde y p_hasta son fechas (incluyen el dia completo).

  PROCEDURE ventas_por_dia   (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE por_medio_pago   (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE por_vendedor     (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR);
  PROCEDURE productos_top    (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_limite IN NUMBER,
                              p_cursor OUT SYS_REFCURSOR);
  PROCEDURE stock_bajo       (p_id_empleado IN NUMBER, p_cursor OUT SYS_REFCURSOR);
END pkg_reporte;
/

CREATE OR REPLACE PACKAGE BODY pkg_reporte AS

  PROCEDURE exigir_admin (p_id_empleado NUMBER) IS
    v_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n
      FROM empleado
     WHERE id_empleado = p_id_empleado AND estado = 'A' AND rol = 'ADMIN';
    IF v_n = 0 THEN
      raise_application_error(-20012, 'Solo el administrador puede consultar los reportes.');
    END IF;
  END exigir_admin;

  PROCEDURE ventas_por_dia (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    exigir_admin(p_id_empleado);
    OPEN p_cursor FOR
      SELECT TRUNC(v.fecha_venta)                                              AS dia,
             SUM(CASE WHEN v.estado = 'EMITIDA' THEN 1 ELSE 0 END)             AS num_ventas,
             NVL(SUM(CASE WHEN v.estado = 'EMITIDA' THEN v.total END), 0)      AS total,
             SUM(CASE WHEN v.estado = 'ANULADA' THEN 1 ELSE 0 END)             AS anuladas
        FROM venta v
        JOIN comprobante cp ON cp.id_venta = v.id_venta
       WHERE (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
       GROUP BY TRUNC(v.fecha_venta)
       ORDER BY dia;
  END ventas_por_dia;

  PROCEDURE por_medio_pago (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    exigir_admin(p_id_empleado);
    OPEN p_cursor FOR
      SELECT pg.medio_pago,
             COUNT(*)      AS num_ventas,
             SUM(v.total)  AS total
        FROM venta v
        JOIN pago pg ON pg.id_venta = v.id_venta
       WHERE v.estado = 'EMITIDA'
         AND (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
       GROUP BY pg.medio_pago
       ORDER BY total DESC;
  END por_medio_pago;

  PROCEDURE por_vendedor (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    exigir_admin(p_id_empleado);
    OPEN p_cursor FOR
      SELECT e.nombres || ' ' || e.apellidos AS vendedor,
             COUNT(*)                        AS num_ventas,
             SUM(v.total)                    AS total,
             ROUND(AVG(v.total), 2)          AS ticket_promedio
        FROM venta v
        JOIN empleado e   ON e.id_empleado = v.id_empleado
        JOIN comprobante cp ON cp.id_venta = v.id_venta
       WHERE v.estado = 'EMITIDA'
         AND (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
       GROUP BY e.id_empleado, e.nombres, e.apellidos
       ORDER BY total DESC;
  END por_vendedor;

  PROCEDURE productos_top (p_id_empleado IN NUMBER, p_desde IN DATE, p_hasta IN DATE, p_limite IN NUMBER,
                           p_cursor OUT SYS_REFCURSOR) IS
    v_limite PLS_INTEGER := LEAST(GREATEST(NVL(p_limite, 10), 1), 100);
  BEGIN
    exigir_admin(p_id_empleado);
    OPEN p_cursor FOR
      SELECT p.codigo,
             p.nombre,
             p.unidad_medida,
             SUM(d.cantidad) AS cantidad,
             SUM(d.subtotal) AS importe
        FROM detalle_venta d
        JOIN venta v    ON v.id_venta = d.id_venta
        JOIN producto p ON p.id_producto = d.id_producto
        JOIN comprobante cp ON cp.id_venta = v.id_venta
       WHERE v.estado = 'EMITIDA'
         AND (p_desde IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
       GROUP BY p.id_producto, p.codigo, p.nombre, p.unidad_medida
       ORDER BY importe DESC
       FETCH FIRST v_limite ROWS ONLY;
  END productos_top;

  PROCEDURE stock_bajo (p_id_empleado IN NUMBER, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    exigir_admin(p_id_empleado);
    OPEN p_cursor FOR
      SELECT p.codigo,
             p.nombre,
             p.unidad_medida,
             p.stock_actual,
             p.stock_minimo
        FROM producto p
       WHERE p.estado = 'A'
         AND p.stock_actual <= p.stock_minimo
       ORDER BY p.stock_actual - p.stock_minimo, p.nombre;
  END stock_bajo;

END pkg_reporte;
/

-- ---------------------------------------------------------------------
-- 9) Permisos para la aplicacion
-- ---------------------------------------------------------------------
BEGIN
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_punto_venta TO kevin_app';
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_caja         TO kevin_app';
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_reporte      TO kevin_app';
  DBMS_OUTPUT.PUT_LINE('Permisos concedidos a KEVIN_APP.');
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('AVISO: el usuario KEVIN_APP no existe; no se concedieron permisos (si la aplicacion usa KEVIN, no hace falta).');
END;
/

-- Todo debe aparecer VALID. Si algo sale INVALID: SHOW ERRORS
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name IN ('PKG_PUNTO_VENTA', 'PKG_CAJA', 'PKG_REPORTE')
 ORDER BY object_name, object_type;

SELECT id_punto_venta, nombre, estado FROM punto_venta ORDER BY 1;
SELECT clave, valor FROM configuracion;
