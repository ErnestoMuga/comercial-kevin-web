-- =====================================================================
-- Comercial Kevin - Sistema de Ventas v1
-- 12_prueba_ticket.sql
-- Prueba del procedimiento PKG_VENTA.TICKET (el comprobante lo arma Oracle).
-- Ejecutar con la conexion del usuario KEVIN usando F5 (Run Script), despues de
-- volver a ejecutar 08_paquete_venta.sql.
-- Requiere los datos de demostracion (productos P001 y P003, un vendedor y un cliente).
-- El resultado aparece en el panel "Script Output".
-- Termina con ROLLBACK: no deja ventas ni cambios de stock.
-- Si el script se detiene por un error antes del ROLLBACK, ejecute ROLLBACK manualmente.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
  v_adm       NUMBER;
  v_vend      NUMBER;
  v_cli       NUMBER;
  v_arroz     NUMBER;
  v_aceite    NUMBER;
  v_venta     NUMBER;
  v_venta_adm NUMBER;
  v_serie     VARCHAR2(10);
  v_num       NUMBER;
  v_total     NUMBER;
  v_texto     CLOB;
BEGIN
  SELECT MIN(id_empleado) INTO v_adm  FROM empleado WHERE rol = 'ADMIN'    AND estado = 'A';
  SELECT MIN(id_empleado) INTO v_vend FROM empleado WHERE rol = 'VENDEDOR' AND estado = 'A';
  SELECT MIN(id_cliente)  INTO v_cli  FROM cliente  WHERE estado = 'A';
  SELECT MIN(id_producto) INTO v_arroz  FROM producto WHERE codigo = 'P001';
  SELECT MIN(id_producto) INTO v_aceite FROM producto WHERE codigo = 'P003';

  IF v_vend IS NULL OR v_cli IS NULL OR v_arroz IS NULL OR v_aceite IS NULL THEN
    raise_application_error(-20999, 'Esta prueba necesita los datos de demostracion (02_datos_demo.sql).');
  END IF;

  DBMS_OUTPUT.PUT_LINE('=== 1. Ticket de una BOLETA pagada en efectivo ===');
  pkg_venta.crear(v_vend, v_cli, v_venta);
  pkg_venta.agregar_item(v_vend, v_venta, v_arroz, 2.5);
  pkg_venta.agregar_item(v_vend, v_venta, v_aceite, 2);
  pkg_venta.finalizar(v_vend, v_venta, 'BOLETA', 'EFECTIVO', 50, v_serie, v_num, v_total);
  pkg_venta.ticket(v_vend, v_venta, v_texto);
  DBMS_OUTPUT.PUT_LINE(v_texto);
  DBMS_OUTPUT.PUT_LINE('(debe mostrar: subtotal 25.00, IGV 4.50, total 29.50, recibido 50.00, vuelto 20.50)');

  DBMS_OUTPUT.PUT_LINE('=== 2. Permisos: un vendedor no ve el ticket de otro ===');
  pkg_venta.crear(v_adm, v_cli, v_venta_adm);
  pkg_venta.agregar_item(v_adm, v_venta_adm, v_aceite, 1);
  pkg_venta.finalizar(v_adm, v_venta_adm, 'BOLETA', 'TARJETA', NULL, v_serie, v_num, v_total);
  BEGIN
    pkg_venta.ticket(v_vend, v_venta_adm, v_texto);
    DBMS_OUTPUT.PUT_LINE('ERROR: el vendedor pudo ver un ticket ajeno.');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Correcto, se rechazo: ' || SQLERRM);
  END;

  pkg_venta.ticket(v_adm, v_venta, v_texto);
  DBMS_OUTPUT.PUT_LINE('El administrador si puede ver el ticket de la venta del vendedor: '
                       || CASE WHEN DBMS_LOB.GETLENGTH(v_texto) > 0 THEN 'OK' ELSE 'VACIO' END);

  DBMS_OUTPUT.PUT_LINE('=== 3. Ticket de una venta ANULADA ===');
  pkg_venta.anular(v_adm, v_venta, 'Prueba de ticket anulado');
  pkg_venta.ticket(v_adm, v_venta, v_texto);
  DBMS_OUTPUT.PUT_LINE(v_texto);

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Pruebas terminadas (ROLLBACK aplicado) ===');
END;
/
