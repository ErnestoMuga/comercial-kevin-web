-- =====================================================================
-- Comercial Kevin - 98_desinstalar_reportes.sql
-- Quita el modulo de reportes (paquetes, triggers, tablas de control y tabla temporal).
-- Conexion: usuario KEVIN. NO borra ventas ni datos del sistema.
-- (Si cargaste datos demo, ejecuta antes 19b_borrar_datos_demo.sql.)
-- =====================================================================
SET DEFINE OFF
SET SERVEROUTPUT ON
DECLARE
  PROCEDURE ejecutar (p_sql IN VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    DBMS_OUTPUT.PUT_LINE('OK  ' || p_sql);
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('--  ' || p_sql || '  (' || SUBSTR(SQLERRM, 1, 80) || ')');
  END ejecutar;
BEGIN
  ejecutar('DROP TRIGGER trg_ctrl_precio');
  ejecutar('DROP TRIGGER trg_ctrl_stock_critico');
  ejecutar('DROP TRIGGER trg_ctrl_anulacion');
  ejecutar('DROP TRIGGER trg_ctrl_caja_diferencia');
  ejecutar('DROP TRIGGER trg_ctrl_venta_atipica');
  ejecutar('DROP PACKAGE pkg_rep_basicos');
  ejecutar('DROP PACKAGE pkg_rep_especificos');
  ejecutar('DROP PACKAGE pkg_rep_complejos');
  ejecutar('DROP PACKAGE pkg_rep_control');
  ejecutar('DROP PACKAGE pkg_rep_util');
  ejecutar('DROP TABLE ctrl_cambio_precio PURGE');
  ejecutar('DROP TABLE ctrl_anulacion PURGE');
  ejecutar('DROP TABLE ctrl_stock_critico PURGE');
  ejecutar('DROP TABLE ctrl_caja_diferencia PURGE');
  ejecutar('DROP TABLE ctrl_venta_atipica PURGE');
  ejecutar('DROP TABLE tmp_rep PURGE');
  ejecutar('DELETE FROM configuracion WHERE clave = ''UMBRAL_VENTA''');
  COMMIT;
END;
/
