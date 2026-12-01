-- =====================================================================
-- Comercial Kevin - 19b_borrar_datos_demo.sql
-- Borra los datos ficticios cargados por 19_datos_demo_historicos.sql.
-- Conexion: usuario KEVIN. No toca tus ventas, productos ni clientes reales.
-- =====================================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

DECLARE
  PROCEDURE borrar (p_titulo IN VARCHAR2, p_sql IN VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    DBMS_OUTPUT.PUT_LINE(RPAD(p_titulo, 28) || SQL%ROWCOUNT || ' filas');
  END borrar;
BEGIN
  borrar('ctrl_venta_atipica', q'[DELETE FROM ctrl_venta_atipica WHERE id_empleado IN (SELECT id_empleado FROM empleado WHERE usuario LIKE 'hist\_%' ESCAPE '\')]');
  borrar('ctrl_anulacion', q'[DELETE FROM ctrl_anulacion WHERE id_vendedor IN (SELECT id_empleado FROM empleado WHERE usuario LIKE 'hist\_%' ESCAPE '\')]');
  borrar('ctrl_caja_diferencia', q'[DELETE FROM ctrl_caja_diferencia WHERE id_empleado IN (SELECT id_empleado FROM empleado WHERE usuario LIKE 'hist\_%' ESCAPE '\')]');
  borrar('ctrl_cambio_precio', q'[DELETE FROM ctrl_cambio_precio WHERE id_producto IN (SELECT id_producto FROM producto WHERE codigo LIKE 'D0%')]');
  borrar('ctrl_stock_critico', q'[DELETE FROM ctrl_stock_critico WHERE id_producto IN (SELECT id_producto FROM producto WHERE codigo LIKE 'D0%')]');
  borrar('movimiento_stock', q'[DELETE FROM movimiento_stock WHERE id_producto IN (SELECT id_producto FROM producto WHERE codigo LIKE 'D0%')]');
  borrar('detalle_venta', q'[DELETE FROM detalle_venta WHERE id_venta IN (SELECT v.id_venta FROM venta v JOIN empleado e ON e.id_empleado = v.id_empleado WHERE e.usuario LIKE 'hist\_%' ESCAPE '\')]');
  borrar('pago', q'[DELETE FROM pago WHERE id_venta IN (SELECT v.id_venta FROM venta v JOIN empleado e ON e.id_empleado = v.id_empleado WHERE e.usuario LIKE 'hist\_%' ESCAPE '\')]');
  borrar('comprobante', q'[DELETE FROM comprobante WHERE id_venta IN (SELECT v.id_venta FROM venta v JOIN empleado e ON e.id_empleado = v.id_empleado WHERE e.usuario LIKE 'hist\_%' ESCAPE '\')]');
  borrar('venta', q'[DELETE FROM venta WHERE id_empleado IN (SELECT id_empleado FROM empleado WHERE usuario LIKE 'hist\_%' ESCAPE '\')]');
  borrar('caja', q'[DELETE FROM caja WHERE id_empleado IN (SELECT id_empleado FROM empleado WHERE usuario LIKE 'hist\_%' ESCAPE '\')]');
  borrar('acceso_log (demo)', q'[DELETE FROM acceso_log WHERE origen = 'demo']');
  borrar('auditoria (demo)', q'[DELETE FROM auditoria WHERE origen = 'demo']');
  borrar('producto', q'[DELETE FROM producto WHERE codigo LIKE 'D0%']');
  borrar('cliente', q'[DELETE FROM cliente c WHERE (c.numero_documento LIKE '39______' OR c.numero_documento LIKE '2099_______') AND NOT EXISTS (SELECT 1 FROM venta v WHERE v.id_cliente = c.id_cliente)]');
  borrar('empleado', q'[DELETE FROM empleado WHERE usuario LIKE 'hist\_%' ESCAPE '\']');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Datos demo eliminados.');
END;
/
