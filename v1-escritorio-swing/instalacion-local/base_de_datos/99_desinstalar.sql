-- =====================================================================
-- Comercial Kevin - Sistema de Ventas
-- 99_desinstalar.sql
--
-- ATENCION: BORRA los usuarios KEVIN y KEVIN_APP con TODO su contenido
-- (tablas, ventas, clientes, productos, empleados). No se puede deshacer.
-- Haga un respaldo antes (ver GUIA_INSTALACION.md).
--
-- Conexion: usuario SYSTEM, servicio XEPDB1. Cierre antes la aplicacion y
-- cualquier conexion abierta con KEVIN (por ejemplo en SQL Developer).
--
-- Para confirmar, cambie  'NO'  por  'SI'  en la linea DEFINE y ejecute con F5.
-- Despues, para instalar de nuevo, ejecute 00_crear_usuarios.sql y 01_instalar_sistema.sql.
-- =====================================================================

SET DEFINE ON
SET SERVEROUTPUT ON

DEFINE confirmar = 'NO'

BEGIN
  IF '&&confirmar' <> 'SI' THEN
    raise_application_error(-20930, 'No se borro nada. Para confirmar, cambie NO por SI en la linea DEFINE confirmar.');
  END IF;
  IF SYS_CONTEXT('USERENV', 'CON_NAME') = 'CDB$ROOT' THEN
    raise_application_error(-20902, 'Esta conectado al contenedor raiz. Conectese con SYSTEM al servicio XEPDB1 (no XE).');
  END IF;

  FOR u IN (SELECT username FROM dba_users WHERE username IN ('KEVIN_APP', 'KEVIN') ORDER BY username DESC) LOOP
    EXECUTE IMMEDIATE 'DROP USER ' || u.username || ' CASCADE';
    DBMS_OUTPUT.PUT_LINE('Usuario ' || u.username || ' eliminado.');
  END LOOP;
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1940 THEN
      raise_application_error(-20931, 'No se puede borrar: hay conexiones abiertas con ese usuario. Cierre la aplicacion y las conexiones de SQL Developer e intente de nuevo.');
    ELSE
      RAISE;
    END IF;
END;
/

UNDEFINE confirmar

-- Verificacion: no debe devolver filas
SELECT username FROM dba_users WHERE username IN ('KEVIN', 'KEVIN_APP');
