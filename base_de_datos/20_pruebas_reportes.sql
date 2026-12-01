-- =====================================================================
-- Comercial Kevin - 20_pruebas_reportes.sql
-- Conexion: usuario KEVIN. Ejecutar con F5 (Script) despues de 18 (y de 19 si quieres datos).
-- Ejecuta los 35 reportes como administrador, cuenta columnas y filas, comprueba que un
-- vendedor NO pueda ver los reportes de administrador y prueba los triggers (con ROLLBACK).
-- Debe terminar con "35 de 35 reportes correctos".
-- =====================================================================
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
  TYPE t_lista IS TABLE OF VARCHAR2(60);
  v_lista t_lista := t_lista(
    'pkg_rep_basicos.b01',
    'pkg_rep_basicos.b02',
    'pkg_rep_basicos.b03',
    'pkg_rep_basicos.b04',
    'pkg_rep_basicos.b05',
    'pkg_rep_basicos.b06',
    'pkg_rep_basicos.b07',
    'pkg_rep_basicos.b08',
    'pkg_rep_basicos.b09',
    'pkg_rep_basicos.b10',
    'pkg_rep_especificos.e01',
    'pkg_rep_especificos.e02',
    'pkg_rep_especificos.e03',
    'pkg_rep_especificos.e04',
    'pkg_rep_especificos.e05',
    'pkg_rep_especificos.e06',
    'pkg_rep_especificos.e07',
    'pkg_rep_especificos.e08',
    'pkg_rep_especificos.e09',
    'pkg_rep_especificos.e10',
    'pkg_rep_complejos.k01',
    'pkg_rep_complejos.k02',
    'pkg_rep_complejos.k03',
    'pkg_rep_complejos.k04',
    'pkg_rep_complejos.k05',
    'pkg_rep_complejos.k06',
    'pkg_rep_complejos.k07',
    'pkg_rep_complejos.k08',
    'pkg_rep_complejos.k09',
    'pkg_rep_complejos.k10',
    'pkg_rep_control.c01',
    'pkg_rep_control.c02',
    'pkg_rep_control.c03',
    'pkg_rep_control.c04',
    'pkg_rep_control.c05');
  v_admin NUMBER;
  v_vend  NUMBER;
  v_cur   SYS_REFCURSOR;
  v_cn    NUMBER;
  v_cols  NUMBER;
  v_desc  DBMS_SQL.DESC_TAB;
  v_txt   VARCHAR2(4000);
  v_filas NUMBER;
  v_ok    NUMBER := 0;
  v_ini   TIMESTAMP;
  v_ms    NUMBER;
BEGIN
  SELECT MIN(id_empleado) INTO v_admin FROM empleado WHERE rol = 'ADMIN' AND estado = 'A';
  DBMS_OUTPUT.PUT_LINE('--- 1) Los 35 reportes (como administrador, sin filtro de fechas) ---');
  FOR i IN 1 .. v_lista.COUNT LOOP
    BEGIN
      v_ini := SYSTIMESTAMP;
      EXECUTE IMMEDIATE 'BEGIN ' || v_lista(i) || '(:1, NULL, NULL, :2); END;' USING v_admin, OUT v_cur;
      v_cn := DBMS_SQL.TO_CURSOR_NUMBER(v_cur);
      DBMS_SQL.DESCRIBE_COLUMNS(v_cn, v_cols, v_desc);
      FOR j IN 1 .. v_cols LOOP
        DBMS_SQL.DEFINE_COLUMN(v_cn, j, v_txt, 4000);
      END LOOP;
      v_filas := 0;
      WHILE DBMS_SQL.FETCH_ROWS(v_cn) > 0 LOOP
        v_filas := v_filas + 1;
      END LOOP;
      DBMS_SQL.CLOSE_CURSOR(v_cn);
      v_ms := ROUND(EXTRACT(SECOND FROM (SYSTIMESTAMP - v_ini)) * 1000 + EXTRACT(MINUTE FROM (SYSTIMESTAMP - v_ini)) * 60000);
      DBMS_OUTPUT.PUT_LINE(RPAD(UPPER(v_lista(i)), 34) || 'OK  ' || LPAD(v_cols, 2) || ' columnas, '
                           || LPAD(v_filas, 6) || ' filas, ' || v_ms || ' ms');
      v_ok := v_ok + 1;
    EXCEPTION
      WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(RPAD(UPPER(v_lista(i)), 34) || 'ERROR: ' || SUBSTR(SQLERRM, 1, 200));
    END;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('=> ' || v_ok || ' de ' || v_lista.COUNT || ' reportes correctos');

  DBMS_OUTPUT.PUT_LINE('--- 2) Permisos: un vendedor no debe poder ver reportes de administrador ---');
  SELECT MIN(id_empleado) INTO v_vend FROM empleado WHERE rol = 'VENDEDOR' AND estado = 'A';
  IF v_vend IS NULL THEN
    DBMS_OUTPUT.PUT_LINE('(no hay vendedores activos; prueba omitida)');
  ELSE
    BEGIN
      pkg_rep_basicos.b01(v_vend, NULL, NULL, v_cur);
      CLOSE v_cur;
      DBMS_OUTPUT.PUT_LINE('B01 como vendedor ........ permitido (correcto)');
    EXCEPTION WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('B01 como vendedor ........ ERROR inesperado: ' || SQLERRM);
    END;
    BEGIN
      pkg_rep_basicos.b07(v_vend, NULL, NULL, v_cur);
      DBMS_OUTPUT.PUT_LINE('B07 como vendedor ........ ERROR: debio rechazarse');
    EXCEPTION WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('B07 como vendedor ........ rechazado (correcto): ' || SUBSTR(SQLERRM, 1, 120));
    END;
  END IF;
END;
/

DECLARE
  v_antes NUMBER;
  v_desp  NUMBER;
  v_id    NUMBER;
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- 3) Disparadores de control (se deshace todo con ROLLBACK) ---');

  SELECT COUNT(*) INTO v_antes FROM ctrl_cambio_precio;
  UPDATE producto SET precio_venta = precio_venta * 1.3 WHERE codigo = (SELECT MIN(codigo) FROM producto);
  SELECT COUNT(*) INTO v_desp FROM ctrl_cambio_precio;
  DBMS_OUTPUT.PUT_LINE('TRG_CTRL_PRECIO ............ ' || CASE WHEN v_desp = v_antes + 1 THEN 'OK' ELSE 'NO DISPARO' END);

  SELECT COUNT(*) INTO v_antes FROM ctrl_stock_critico;
  UPDATE producto SET stock_actual = 0, stock_minimo = GREATEST(stock_minimo, 1)
   WHERE codigo = (SELECT MIN(codigo) FROM producto WHERE stock_actual > 0);
  SELECT COUNT(*) INTO v_desp FROM ctrl_stock_critico;
  DBMS_OUTPUT.PUT_LINE('TRG_CTRL_STOCK_CRITICO ..... ' || CASE WHEN v_desp = v_antes + 1 THEN 'OK' ELSE 'NO DISPARO' END);

  SELECT MIN(id_venta) INTO v_id FROM venta WHERE estado = 'EMITIDA';
  IF v_id IS NULL THEN
    DBMS_OUTPUT.PUT_LINE('TRG_CTRL_ANULACION / VENTA_ATIPICA: no hay ventas para probar');
  ELSE
    SELECT COUNT(*) INTO v_antes FROM ctrl_venta_atipica;
    UPDATE venta SET subtotal = 847.46, igv = 152.54, total = 1000 WHERE id_venta = v_id;
    SELECT COUNT(*) INTO v_desp FROM ctrl_venta_atipica;
    DBMS_OUTPUT.PUT_LINE('TRG_CTRL_VENTA_ATIPICA ..... ' || CASE WHEN v_desp = v_antes + 1 THEN 'OK' ELSE 'NO DISPARO' END);

    SELECT COUNT(*) INTO v_antes FROM ctrl_anulacion;
    UPDATE venta SET estado = 'ANULADA', fecha_anulacion = fecha_venta + 3 / 1440,
                     id_empleado_anula = id_empleado, motivo_anulacion = 'Prueba de trigger'
     WHERE id_venta = v_id;
    SELECT COUNT(*) INTO v_desp FROM ctrl_anulacion;
    DBMS_OUTPUT.PUT_LINE('TRG_CTRL_ANULACION ......... ' || CASE WHEN v_desp = v_antes + 1 THEN 'OK' ELSE 'NO DISPARO' END);
  END IF;
  DBMS_OUTPUT.PUT_LINE('TRG_CTRL_CAJA_DIFERENCIA ... se dispara al cerrar una caja con diferencia (probar desde la aplicacion)');
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Cambios de prueba deshechos (ROLLBACK).');
END;
/
