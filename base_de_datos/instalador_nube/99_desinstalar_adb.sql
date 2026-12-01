-- =====================================================================
-- Comercial Kevin - 99_desinstalar_adb.sql
-- BORRA TODO el sistema (usuarios KEVIN y KEVIN_APP con sus datos).
-- Conexion: ADMIN. Cierre antes la aplicacion (detenga el servicio).
-- =====================================================================
SET SERVEROUTPUT ON
BEGIN
  FOR u IN (SELECT username FROM all_users WHERE username IN ('KEVIN_APP', 'KEVIN') ORDER BY username DESC) LOOP
    EXECUTE IMMEDIATE 'DROP USER ' || u.username || ' CASCADE';
    DBMS_OUTPUT.PUT_LINE('Usuario ' || u.username || ' eliminado.');
  END LOOP;
END;
/
SELECT username FROM all_users WHERE username IN ('KEVIN', 'KEVIN_APP');
