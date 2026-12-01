-- =====================================================================
-- Comercial Kevin - Sistema de Ventas v1
-- 10_paquete_empleado.sql
-- Paquete PKG_EMPLEADO: administracion de empleados y sus accesos
-- Ejecutar con la conexion del usuario KEVIN usando F5
--
-- Reglas:
--   * Todo lo de empleados es solo para ADMIN, excepto cambiar_mi_clave
--     (cualquier empleado activo puede cambiar su propia contraseña).
--   * Las contraseñas se guardan como hash SHA-256 (nunca en texto plano).
--   * El DNI y el usuario no se modifican una vez creado el empleado.
--   * Un administrador no puede desactivar su propia cuenta ni cambiar su propio rol;
--     asi siempre queda al menos un ADMIN activo.
--   * No se eliminan empleados: se desactivan (sus ventas conservan el historial).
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
             CASE WHEN e.bloqueado_hasta IS NOT NULL AND e.bloqueado_hasta > LOCALTIMESTAMP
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

-- Debe mostrar PACKAGE y PACKAGE BODY con estado VALID (si no: SHOW ERRORS)
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'PKG_EMPLEADO'
 ORDER BY object_type;
