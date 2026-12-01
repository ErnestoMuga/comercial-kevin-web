-- =====================================================================
-- Comercial Kevin - Sistema de Ventas v1
-- 09_pruebas_venta.sql
-- Ejecutar con la conexion del usuario KEVIN usando F5 (Run Script)
-- Requiere los datos de 03_datos.sql (productos P001 arroz y P003 aceite,
-- clientes DNI 45871236 y RUC 20512345678).
-- Los pasos "DEBE FALLAR" muestran un error ORA-200xx: es lo esperado.
-- Termina con ROLLBACK: no deja ventas ni cambios de stock.
-- =====================================================================

VAR id_admin  NUMBER
VAR id_vend   NUMBER
VAR nom       VARCHAR2(200)
VAR rol       VARCHAR2(10)
VAR id_dni    NUMBER
VAR id_ruc    NUMBER
VAR p_arroz   NUMBER
VAR p_aceite  NUMBER
VAR id_venta  NUMBER
VAR id_venta2 NUMBER
VAR id_venta3 NUMBER
VAR serie     VARCHAR2(10)
VAR numero    NUMBER
VAR total     NUMBER
VAR rc        REFCURSOR

EXEC pkg_seguridad.login('admin', 'admin123', :id_admin, :nom, :rol);
EXEC pkg_seguridad.login('vendedor1', 'ventas123', :id_vend, :nom, :rol);

BEGIN
  SELECT id_cliente INTO :id_dni FROM cliente WHERE tipo_documento = 'DNI' AND numero_documento = '45871236';
  SELECT id_cliente INTO :id_ruc FROM cliente WHERE tipo_documento = 'RUC' AND numero_documento = '20512345678';
  SELECT id_producto INTO :p_arroz  FROM producto WHERE codigo = 'P001';
  SELECT id_producto INTO :p_aceite FROM producto WHERE codigo = 'P003';
END;
/

PROMPT === STOCK ANTES (arroz 100, aceite 40) ===
SELECT codigo, nombre, stock_actual FROM producto WHERE codigo IN ('P001', 'P003') ORDER BY codigo;

PROMPT === 1. VENTA CON BOLETA, PAGO EN EFECTIVO (la hace el vendedor) ===
EXEC pkg_venta.crear(:id_vend, :id_dni, :id_venta);
EXEC pkg_venta.agregar_item(:id_vend, :id_venta, :p_arroz, 2.5);
EXEC pkg_venta.agregar_item(:id_vend, :id_venta, :p_aceite, 2);

PROMPT --- DEBE FALLAR (ORA-20051): producto por unidad con cantidad decimal
EXEC pkg_venta.agregar_item(:id_vend, :id_venta, :p_aceite, 1.5);

PROMPT --- DEBE FALLAR (ORA-20059): producto repetido en la misma venta
EXEC pkg_venta.agregar_item(:id_vend, :id_venta, :p_arroz, 1);

PROMPT --- DEBE FALLAR (ORA-20056): efectivo insuficiente (el total es 29.50)
EXEC pkg_venta.finalizar(:id_vend, :id_venta, 'BOLETA', 'EFECTIVO', 10, :serie, :numero, :total);

EXEC pkg_venta.finalizar(:id_vend, :id_venta, 'BOLETA', 'EFECTIVO', 50, :serie, :numero, :total);
PRINT serie
PRINT numero
PRINT total

PROMPT --- Cabecera: subtotal 25.00 + IGV 4.50 = total 29.50, vuelto 20.50
EXEC pkg_venta.cabecera(:id_venta, :rc);
PRINT rc

PROMPT --- Detalle: arroz 2.5 x 4.20 = 10.50 y aceite 2 x 9.50 = 19.00
EXEC pkg_venta.detalle(:id_venta, :rc);
PRINT rc

PROMPT --- Stock despues (arroz 97.5, aceite 38) y movimientos de salida
SELECT codigo, nombre, stock_actual FROM producto WHERE codigo IN ('P001', 'P003') ORDER BY codigo;
SELECT p.codigo, m.tipo, m.cantidad, m.stock_resultante, m.observacion
  FROM movimiento_stock m JOIN producto p ON p.id_producto = m.id_producto
 WHERE m.id_venta = :id_venta ORDER BY m.id_movimiento;

PROMPT --- DEBE FALLAR (ORA-20050): una venta finalizada no admite mas items
EXEC pkg_venta.agregar_item(:id_vend, :id_venta, :p_aceite, 1);

PROMPT === 2. STOCK INSUFICIENTE Y FACTURA ===
EXEC pkg_venta.crear(:id_vend, :id_dni, :id_venta2);

PROMPT --- DEBE FALLAR (ORA-20052): stock insuficiente
EXEC pkg_venta.agregar_item(:id_vend, :id_venta2, :p_aceite, 999);

EXEC pkg_venta.agregar_item(:id_vend, :id_venta2, :p_aceite, 1);

PROMPT --- DEBE FALLAR (ORA-20054): factura a un cliente con DNI
EXEC pkg_venta.finalizar(:id_vend, :id_venta2, 'FACTURA', 'TARJETA', NULL, :serie, :numero, :total);

PROMPT --- Misma venta como boleta con Yape/Plin (se cobra el total exacto)
EXEC pkg_venta.finalizar(:id_vend, :id_venta2, 'BOLETA', 'YAPE_PLIN', NULL, :serie, :numero, :total);
PRINT serie
PRINT numero

PROMPT === 3. FACTURA A CLIENTE CON RUC ===
EXEC pkg_venta.crear(:id_vend, :id_ruc, :id_venta3);
EXEC pkg_venta.agregar_item(:id_vend, :id_venta3, :p_arroz, 10);
EXEC pkg_venta.finalizar(:id_vend, :id_venta3, 'FACTURA', 'TRANSFERENCIA', NULL, :serie, :numero, :total);
PRINT serie
PRINT numero
PRINT total

PROMPT --- DEBE FALLAR (ORA-20053): venta sin productos
VAR id_venta4 NUMBER
EXEC pkg_venta.crear(:id_vend, :id_dni, :id_venta4);
EXEC pkg_venta.finalizar(:id_vend, :id_venta4, 'BOLETA', 'TARJETA', NULL, :serie, :numero, :total);

PROMPT === 4. ANULAR ===
PROMPT --- DEBE FALLAR (ORA-20012): el vendedor no puede anular
EXEC pkg_venta.anular(:id_vend, :id_venta, 'Intento del vendedor');

PROMPT --- DEBE FALLAR (ORA-20060): falta el motivo
EXEC pkg_venta.anular(:id_admin, :id_venta, '  ');

EXEC pkg_venta.anular(:id_admin, :id_venta, 'Error en la cantidad de arroz');

PROMPT --- Stock restituido (arroz 90 por la factura de 10 kg; aceite 39 por la venta 2)
SELECT codigo, nombre, stock_actual FROM producto WHERE codigo IN ('P001', 'P003') ORDER BY codigo;

PROMPT --- DEBE FALLAR (ORA-20057): la venta ya esta anulada
EXEC pkg_venta.anular(:id_admin, :id_venta, 'Segunda anulacion');

PROMPT === 5. LISTAR (el vendedor ve solo sus ventas; el admin ve todas) ===
EXEC pkg_venta.listar(:id_vend, TRUNC(SYSDATE), TRUNC(SYSDATE), NULL, :rc);
PRINT rc

EXEC pkg_venta.listar(:id_admin, TRUNC(SYSDATE), TRUNC(SYSDATE), 'ANULADA', :rc);
PRINT rc

ROLLBACK;
PROMPT === Pruebas terminadas (ROLLBACK aplicado) ===
