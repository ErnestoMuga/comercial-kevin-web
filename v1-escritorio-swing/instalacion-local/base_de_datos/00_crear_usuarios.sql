-- =====================================================================
-- Comercial Kevin - Sistema de Ventas
-- 00_crear_usuarios.sql
--
-- Ejecutar UNA VEZ, en la computadora donde esta Oracle (el servidor).
-- Conexion: usuario SYSTEM, servicio XEPDB1  (no usar el servicio XE).
--
-- Crea dos usuarios de Oracle:
--   KEVIN      dueno de las tablas y los paquetes del sistema.
--   KEVIN_APP  usuario que usa la aplicacion Java. Solo puede ejecutar los
--              paquetes del sistema: no puede leer ni modificar las tablas
--              directamente (mas seguro si varias computadoras se conectan).
--
-- ANTES DE EJECUTAR: escribe las dos contrasenas en las lineas DEFINE.
--   * Minimo 8 caracteres.
--   * Solo letras sin tilde, numeros y los simbolos  _ # $ . -
--   * No uses el simbolo ampersand ni comillas.
--   * Deben ser distintas entre si.
-- Cuando termine, vuelve a escribir CAMBIAR en estas lineas para no dejar
-- las contrasenas guardadas en el archivo.
-- =====================================================================

SET DEFINE ON
SET SERVEROUTPUT ON

DEFINE clave_kevin = 'CAMBIAR'
DEFINE clave_app   = 'CAMBIAR'

DECLARE
  v_kevin VARCHAR2(200) := '&&clave_kevin';
  v_app   VARCHAR2(200) := '&&clave_app';
  v_n     NUMBER;

  PROCEDURE validar (p_clave VARCHAR2, p_usuario VARCHAR2) IS
  BEGIN
    IF p_clave = 'CAMBIAR' THEN
      raise_application_error(-20900, 'Edite las lineas DEFINE al inicio del script y escriba una contrasena para ' || p_usuario || '.');
    END IF;
    IF LENGTH(p_clave) < 8 OR REGEXP_LIKE(p_clave, '[^A-Za-z0-9_#$.-]') THEN
      raise_application_error(-20900, 'La contrasena de ' || p_usuario || ' debe tener al menos 8 caracteres y usar solo letras, numeros y los simbolos _ # $ . -');
    END IF;
  END validar;
BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') = 'CDB$ROOT' THEN
    raise_application_error(-20902, 'Esta conectado al contenedor raiz. Conectese con SYSTEM al servicio XEPDB1 (no XE).');
  END IF;

  validar(v_kevin, 'KEVIN');
  validar(v_app, 'KEVIN_APP');
  IF v_kevin = v_app THEN
    raise_application_error(-20900, 'Las contrasenas de KEVIN y KEVIN_APP deben ser distintas.');
  END IF;

  SELECT COUNT(*) INTO v_n FROM dba_users WHERE username IN ('KEVIN', 'KEVIN_APP');
  IF v_n > 0 THEN
    raise_application_error(-20901, 'Ya existen los usuarios KEVIN o KEVIN_APP. Para empezar de cero ejecute 99_desinstalar.sql.');
  END IF;

  EXECUTE IMMEDIATE 'CREATE USER kevin IDENTIFIED BY "' || v_kevin || '" '
                 || 'DEFAULT TABLESPACE users TEMPORARY TABLESPACE temp QUOTA UNLIMITED ON users';
  EXECUTE IMMEDIATE 'GRANT CREATE SESSION, CREATE TABLE, CREATE SEQUENCE, CREATE VIEW, '
                 || 'CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE, CREATE JOB TO kevin';

  EXECUTE IMMEDIATE 'CREATE USER kevin_app IDENTIFIED BY "' || v_app || '"';
  EXECUTE IMMEDIATE 'GRANT CREATE SESSION TO kevin_app';

  DBMS_OUTPUT.PUT_LINE('Usuarios KEVIN y KEVIN_APP creados correctamente.');
END;
/

UNDEFINE clave_kevin
UNDEFINE clave_app

-- Verificacion: deben aparecer los dos usuarios con estado OPEN
SELECT username, account_status
  FROM dba_users
 WHERE username IN ('KEVIN', 'KEVIN_APP')
 ORDER BY username;
