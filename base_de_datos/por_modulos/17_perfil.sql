-- =====================================================================
-- Comercial Kevin - 17_perfil.sql
-- PKG_PERFIL: lo que cada empleado puede ver de SI MISMO (menu de usuario).
--   MI_INFORMACION  datos personales + fecha del acceso anterior
--   MIS_ACCESOS     sus ultimos 10 intentos de inicio de sesion
--
-- Ejecutar con el usuario KEVIN (F5). No cambia tablas ni borra datos.
-- Se puede ejecutar mas de una vez sin problema.
-- =====================================================================
SET SERVEROUTPUT ON

CREATE OR REPLACE PACKAGE pkg_perfil AS
  -- Datos del propio empleado. ULTIMO_ACCESO = el ingreso correcto ANTERIOR al actual (NULL si es el primero).
  PROCEDURE mi_informacion (p_id_empleado IN NUMBER, p_cursor OUT SYS_REFCURSOR);

  -- Sus ultimos 10 intentos de ingreso (correctos o fallidos), del mas reciente al mas antiguo.
  PROCEDURE mis_accesos (p_id_empleado IN NUMBER, p_cursor OUT SYS_REFCURSOR);
END pkg_perfil;
/

CREATE OR REPLACE PACKAGE BODY pkg_perfil AS

  PROCEDURE mi_informacion (p_id_empleado IN NUMBER, p_cursor OUT SYS_REFCURSOR) IS
    v_n       NUMBER;
    v_ultimo  TIMESTAMP;
  BEGIN
    SELECT COUNT(*) INTO v_n FROM empleado WHERE id_empleado = p_id_empleado;
    IF v_n = 0 THEN
      raise_application_error(-20110, 'No se encontró tu cuenta de empleado.');
    END IF;

    -- El ingreso actual ya esta registrado como el mas reciente: el "anterior" es el segundo
    BEGIN
      SELECT l.fecha
        INTO v_ultimo
        FROM acceso_log l
       WHERE l.id_empleado = p_id_empleado
         AND l.resultado   = 'EXITO'
       ORDER BY l.fecha DESC, l.id_acceso DESC
       OFFSET 1 ROWS FETCH NEXT 1 ROWS ONLY;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN v_ultimo := NULL;
    END;

    OPEN p_cursor FOR
      SELECT e.id_empleado,
             e.dni,
             e.nombres,
             e.apellidos,
             e.telefono,
             e.usuario,
             e.rol,
             e.estado,
             v_ultimo AS ultimo_acceso
        FROM empleado e
       WHERE e.id_empleado = p_id_empleado;
  END mi_informacion;

  PROCEDURE mis_accesos (p_id_empleado IN NUMBER, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT l.fecha, l.resultado
        FROM acceso_log l
       WHERE l.id_empleado = p_id_empleado
       ORDER BY l.fecha DESC, l.id_acceso DESC
       FETCH FIRST 10 ROWS ONLY;
  END mis_accesos;

END pkg_perfil;
/

SHOW ERRORS PACKAGE BODY pkg_perfil

BEGIN
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_perfil TO kevin_app';
  DBMS_OUTPUT.PUT_LINE('Permiso concedido a KEVIN_APP.');
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('AVISO: el usuario KEVIN_APP no existe; no se concedio el permiso (si la aplicacion usa KEVIN, no hace falta).');
END;
/

-- Verificacion: debe decir VALID
SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'PKG_PERFIL';
