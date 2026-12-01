-- =====================================================================
-- Comercial Kevin - Sistema de Ventas  (version Oracle Cloud)
-- 00_crear_usuarios_adb.sql
--
-- Ejecutar UNA VEZ en la Autonomous Database.
-- Conexion: usuario ADMIN, servicio  <nombre>_tp  (o _high), con el wallet.
--
-- Crea dos usuarios:
--   KEVIN      dueno de las tablas y los paquetes del sistema.
--   KEVIN_APP  usuario que usa la aplicacion Java (solo ejecuta paquetes).
--
-- ANTES DE EJECUTAR: escribe las dos contrasenas en las lineas DEFINE.
--   * Autonomous Database exige de 12 a 30 caracteres, con al menos una
--     mayuscula, una minuscula y un numero.
--   * No uses comillas ni el simbolo ampersand. Deben ser distintas entre si.
--   * No incluyas la palabra "kevin" ni "admin" dentro de la contrasena.
-- Cuando termine, vuelve a escribir CAMBIAR en estas lineas.
-- =====================================================================

SET DEFINE ON
SET SERVEROUTPUT ON

DEFINE clave_kevin = 'CAMBIAR'
DEFINE clave_app   = 'CAMBIAR'

DECLARE
  v_kevin VARCHAR2(200) := '&&clave_kevin';
  v_app   VARCHAR2(200) := '&&clave_app';
  v_n     NUMBER;
  v_ts    VARCHAR2(128);

  PROCEDURE validar (p_clave VARCHAR2, p_usuario VARCHAR2) IS
  BEGIN
    IF p_clave = 'CAMBIAR' THEN
      raise_application_error(-20900, 'Edite las lineas DEFINE al inicio del script y escriba una contrasena para ' || p_usuario || '.');
    END IF;
    IF LENGTH(p_clave) < 12 OR LENGTH(p_clave) > 30
       OR NOT REGEXP_LIKE(p_clave, '[A-Z]') OR NOT REGEXP_LIKE(p_clave, '[a-z]') OR NOT REGEXP_LIKE(p_clave, '[0-9]')
       OR REGEXP_LIKE(p_clave, '["&'']') THEN
      raise_application_error(-20900, 'La contrasena de ' || p_usuario || ' debe tener de 12 a 30 caracteres, con mayuscula, minuscula y numero, sin comillas ni ampersand.');
    END IF;
    IF LOWER(p_clave) LIKE '%kevin%' OR LOWER(p_clave) LIKE '%admin%' THEN
      raise_application_error(-20900, 'La contrasena de ' || p_usuario || ' no debe contener las palabras kevin ni admin.');
    END IF;
  END validar;
BEGIN
  validar(v_kevin, 'KEVIN');
  validar(v_app, 'KEVIN_APP');
  IF v_kevin = v_app THEN
    raise_application_error(-20900, 'Las contrasenas de KEVIN y KEVIN_APP deben ser distintas.');
  END IF;

  SELECT COUNT(*) INTO v_n FROM all_users WHERE username IN ('KEVIN', 'KEVIN_APP');
  IF v_n > 0 THEN
    raise_application_error(-20901, 'Ya existen los usuarios KEVIN o KEVIN_APP. Para empezar de cero ejecute 99_desinstalar_adb.sql.');
  END IF;

  -- Tablespace por defecto de la base (en Autonomous se llama DATA)
  SELECT default_tablespace INTO v_ts FROM user_users;

  EXECUTE IMMEDIATE 'CREATE USER kevin IDENTIFIED BY "' || v_kevin || '" '
                 || 'DEFAULT TABLESPACE ' || v_ts || ' QUOTA UNLIMITED ON ' || v_ts;
  EXECUTE IMMEDIATE 'GRANT CREATE SESSION, CREATE TABLE, CREATE SEQUENCE, CREATE VIEW, '
                 || 'CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE, CREATE JOB TO kevin';

  EXECUTE IMMEDIATE 'CREATE USER kevin_app IDENTIFIED BY "' || v_app || '"';
  EXECUTE IMMEDIATE 'GRANT CREATE SESSION TO kevin_app';

  DBMS_OUTPUT.PUT_LINE('Usuarios KEVIN y KEVIN_APP creados (tablespace ' || v_ts || ').');
END;
/

UNDEFINE clave_kevin
UNDEFINE clave_app

-- Verificacion: deben aparecer los dos usuarios con estado OPEN
SELECT username, account_status
  FROM dba_users
 WHERE username IN ('KEVIN', 'KEVIN_APP')
 ORDER BY username;
