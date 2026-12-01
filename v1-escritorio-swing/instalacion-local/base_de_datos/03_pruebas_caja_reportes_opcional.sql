-- =====================================================================
-- Comercial Kevin - Sistema de Ventas
-- 16_pruebas_caja_reportes.sql
-- Prueba de puntos de venta, caja fija, venta con caja, barrido diario y reportes.
-- Ejecutar con KEVIN y F5 (Run Script), despues de 15 y 08. Requiere los datos de
-- demostracion (admin, vendedor1, un cliente y el producto P003).
-- Termina con ROLLBACK: no deja cajas, ventas ni retiros.
-- Si ya hay una caja ABIERTA de verdad, cierrala antes de probar.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
COMMIT;

DECLARE
  v_adm     NUMBER;
  v_vend    NUMBER;
  v_cli     NUMBER;
  v_aceite  NUMBER;
  v_pv      NUMBER;
  v_venta   NUMBER;
  v_serie   VARCHAR2(10);
  v_num     NUMBER;
  v_total   NUMBER;
  v_caja    NUMBER;
  v_monto   NUMBER;
  v_nombre  VARCHAR2(100);
  v_rc      SYS_REFCURSOR;
  v_n       NUMBER;
BEGIN
  SELECT id_empleado INTO v_adm  FROM empleado WHERE usuario = 'admin';
  SELECT id_empleado INTO v_vend FROM empleado WHERE usuario = 'vendedor1';
  SELECT MIN(id_cliente)  INTO v_cli    FROM cliente  WHERE estado = 'A';
  SELECT MIN(id_producto) INTO v_aceite FROM producto WHERE codigo = 'P003';
  SELECT MIN(id_punto_venta) INTO v_pv  FROM punto_venta WHERE estado = 'A';

  DBMS_OUTPUT.PUT_LINE('=== 1. Punto de venta por defecto ===');
  SELECT COUNT(*) INTO v_n FROM punto_venta WHERE estado = 'A';
  DBMS_OUTPUT.PUT_LINE('Puntos de venta activos: ' || v_n);

  DBMS_OUTPUT.PUT_LINE('=== 2. Vender SIN caja abierta debe fallar ===');
  BEGIN
    pkg_venta.crear(v_vend, v_cli, 0, v_venta);
    DBMS_OUTPUT.PUT_LINE('ERROR: permitio vender sin caja.');
  EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('Correcto, rechazado: ' || SQLERRM);
  END;

  DBMS_OUTPUT.PUT_LINE('=== 3. Abrir caja: el monto lo pone el sistema (fondo fijo) ===');
  pkg_caja.proxima_apertura(v_pv, v_monto);
  DBMS_OUTPUT.PUT_LINE('Se abriria con S/ ' || v_monto);
  pkg_caja.abrir(v_vend, v_pv, v_caja);
  SELECT monto_inicial INTO v_monto FROM caja WHERE id_caja = v_caja;
  DBMS_OUTPUT.PUT_LINE('Caja ' || v_caja || ' abierta con S/ ' || v_monto);

  DBMS_OUTPUT.PUT_LINE('=== 4. No se puede abrir otra caja en el mismo punto de venta ===');
  BEGIN
    pkg_caja.abrir(v_adm, v_pv, v_n);
    DBMS_OUTPUT.PUT_LINE('ERROR: permitio abrir dos cajas en el mismo punto.');
  EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('Correcto, rechazado: ' || SQLERRM);
  END;

  DBMS_OUTPUT.PUT_LINE('=== 5. Ventas: 2 aceites EFECTIVO (19.00) y 1 aceite TARJETA (9.50) ===');
  pkg_venta.crear(v_vend, v_cli, v_caja, v_venta);
  pkg_venta.agregar_item(v_vend, v_venta, v_aceite, 2);
  pkg_venta.finalizar(v_vend, v_venta, 'BOLETA', 'EFECTIVO', 20, v_serie, v_num, v_total);
  pkg_venta.crear(v_vend, v_cli, v_caja, v_venta);
  pkg_venta.agregar_item(v_vend, v_venta, v_aceite, 1);
  pkg_venta.finalizar(v_vend, v_venta, 'BOLETA', 'TARJETA', NULL, v_serie, v_num, v_total);

  DBMS_OUTPUT.PUT_LINE('=== 6. Otro empleado no puede vender en la caja de vendedor1 ===');
  BEGIN
    pkg_venta.crear(v_adm, v_cli, v_caja, v_venta);
    DBMS_OUTPUT.PUT_LINE('ERROR: vendio en caja ajena.');
  EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('Correcto, rechazado: ' || SQLERRM);
  END;

  DBMS_OUTPUT.PUT_LINE('=== 7. Cierre: contando 110 (esperado 119, faltan 9) ===');
  BEGIN
    pkg_caja.cerrar(v_vend, 110, NULL, v_caja);
    DBMS_OUTPUT.PUT_LINE('ERROR: cerro con diferencia y sin observacion.');
  EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('Correcto, sin observacion fue rechazado: ' || SQLERRM);
  END;
  pkg_caja.cerrar(v_vend, 110, 'Faltaron 9 soles de vuelto', v_caja);
  FOR c IN (SELECT efectivo_esperado, efectivo_contado, diferencia FROM caja WHERE id_caja = v_caja) LOOP
    DBMS_OUTPUT.PUT_LINE('esperado ' || c.efectivo_esperado || ' | contado ' || c.efectivo_contado
                         || ' | diferencia ' || c.diferencia || '  (esperado 119, diferencia -9)');
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('=== 8. Mismo dia: el siguiente vendedor abre con lo que dejo el anterior ===');
  pkg_caja.abrir(v_adm, v_pv, v_caja);
  SELECT monto_inicial INTO v_monto FROM caja WHERE id_caja = v_caja;
  DBMS_OUTPUT.PUT_LINE('El admin abrio con S/ ' || v_monto || '  (debe ser 110)');

  DBMS_OUTPUT.PUT_LINE('=== 9. El administrador cierra su caja sin diferencia ===');
  pkg_caja.cerrar(v_adm, 110, NULL, v_caja);
  DBMS_OUTPUT.PUT_LINE('Caja ' || v_caja || ' cerrada (110 esperado, 110 contado, sin diferencia).');

  DBMS_OUTPUT.PUT_LINE('=== 10. Barrido de las 23:59: se retira el excedente y queda el fondo ===');
  pkg_caja.barrido_diario;
  FOR d IN (SELECT saldo_antes, retiro, reposicion, fondo_dejado FROM cierre_dia
             WHERE id_punto_venta = v_pv ORDER BY id_cierre_dia DESC FETCH FIRST 1 ROW ONLY) LOOP
    DBMS_OUTPUT.PUT_LINE('Saldo ' || d.saldo_antes || ' | retiro ' || d.retiro || ' | queda ' || d.fondo_dejado
                         || '  (retiro 10, queda 100)');
  END LOOP;
  pkg_caja.proxima_apertura(v_pv, v_monto);
  DBMS_OUTPUT.PUT_LINE('La siguiente caja abre con S/ ' || v_monto || '  (debe ser 100)');

  DBMS_OUTPUT.PUT_LINE('=== 11. Puntos de venta: el administrador fija la cantidad ===');
  BEGIN
    pkg_punto_venta.fijar_cantidad(v_vend, 2);
    DBMS_OUTPUT.PUT_LINE('ERROR: un vendedor cambio los puntos de venta.');
  EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('Correcto, el vendedor fue rechazado: ' || SQLERRM);
  END;
  pkg_punto_venta.fijar_cantidad(v_adm, 3);
  SELECT COUNT(*) INTO v_n FROM punto_venta WHERE estado = 'A';
  DBMS_OUTPUT.PUT_LINE('Activos tras fijar 3: ' || v_n);
  pkg_punto_venta.fijar_cantidad(v_adm, 1);
  SELECT COUNT(*) INTO v_n FROM punto_venta WHERE estado = 'A';
  DBMS_OUTPUT.PUT_LINE('Activos tras volver a 1: ' || v_n);

  DBMS_OUTPUT.PUT_LINE('=== 12. Reportes: solo el administrador ===');
  BEGIN
    pkg_reporte.ventas_por_dia(v_vend, NULL, NULL, v_rc);
    DBMS_OUTPUT.PUT_LINE('ERROR: el vendedor pudo ver reportes.');
  EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('Correcto, el vendedor fue rechazado: ' || SQLERRM);
  END;

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Pruebas terminadas (ROLLBACK aplicado) ===');
END;
/
