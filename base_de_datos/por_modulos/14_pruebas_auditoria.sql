-- =====================================================================
-- Comercial Kevin - Sistema de Ventas
-- 14_pruebas_auditoria.sql
-- Prueba de la auditoria y del bloqueo por intentos fallidos.
-- Ejecutar con la conexion del usuario KEVIN usando F5 (Run Script),
-- despues de 13_auditoria_acceso.sql y de volver a ejecutar 04, 06, 08 y 10.
-- Requiere los datos de demostracion (usuarios admin y vendedor1, producto P010).
-- Resultado en el panel "Script Output".
-- Los registros de ACCESO_LOG de la prueba 1 permanecen (un registro de accesos
-- no se deshace); lo demas termina con ROLLBACK.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
COMMIT;

PROMPT === 1. BLOQUEO POR INTENTOS FALLIDOS ===
DECLARE
  v_id     NUMBER;
  v_nombre VARCHAR2(200);
  v_rol    VARCHAR2(10);
  v_adm    NUMBER;
  v_vend   NUMBER;

  PROCEDURE intentar (p_titulo VARCHAR2, p_usuario VARCHAR2, p_clave VARCHAR2) IS
  BEGIN
    pkg_seguridad.login(p_usuario, p_clave, v_id, v_nombre, v_rol);
    DBMS_OUTPUT.PUT_LINE(RPAD(p_titulo, 38) || '-> ACCESO CONCEDIDO (' || v_rol || ')');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE(RPAD(p_titulo, 38) || '-> ' || SQLERRM);
  END intentar;
BEGIN
  -- Punto de partida limpio
  UPDATE empleado SET intentos_fallidos = 0, bloqueado_hasta = NULL WHERE usuario = 'vendedor1';
  COMMIT;

  FOR i IN 1 .. 4 LOOP
    intentar('Clave incorrecta, intento ' || i, 'vendedor1', 'clave_mala');
  END LOOP;
  intentar('Clave incorrecta, intento 5 (bloquea)', 'vendedor1', 'clave_mala');
  intentar('Clave CORRECTA pero cuenta bloqueada', 'vendedor1', 'ventas123');
  intentar('Usuario que no existe', 'fantasma', 'x');

  -- El administrador desbloquea y la cuenta vuelve a funcionar
  SELECT id_empleado INTO v_adm FROM empleado WHERE usuario = 'admin';
  SELECT id_empleado INTO v_vend FROM empleado WHERE usuario = 'vendedor1';
  pkg_empleado.desbloquear(v_adm, v_vend);
  COMMIT;   -- importante: libera la fila antes del siguiente login
  intentar('Clave correcta tras desbloquear', 'vendedor1', 'ventas123');
END;
/

PROMPT --- Registro de accesos (los 12 mas recientes)
SELECT TO_CHAR(fecha, 'HH24:MI:SS') AS hora, usuario, resultado
  FROM (SELECT * FROM acceso_log ORDER BY id_acceso DESC)
 WHERE ROWNUM <= 12
 ORDER BY hora;

PROMPT
PROMPT === 2. AUDITORIA DE CAMBIOS HECHOS DESDE EL SISTEMA ===
DECLARE
  v_adm   NUMBER;
  v_prod  NUMBER;
  v_nom   producto.nombre%TYPE;
  v_cat   producto.id_categoria%TYPE;
  v_min   producto.stock_minimo%TYPE;
BEGIN
  SELECT id_empleado INTO v_adm FROM empleado WHERE usuario = 'admin';
  SELECT id_producto, nombre, id_categoria, stock_minimo
    INTO v_prod, v_nom, v_cat, v_min
    FROM producto WHERE codigo = 'P010';

  -- El administrador sube el precio del lapicero a 1.20 usando el paquete (como hace la web)
  pkg_producto.actualizar(v_adm, v_prod, v_nom, v_cat, 1.20, v_min);
END;
/

PROMPT --- Debe aparecer: usuario admin, campo precio_venta, 1.00 -> 1.20
SELECT TO_CHAR(a.fecha, 'HH24:MI:SS') AS hora,
       NVL(e.usuario, '(directo en BD)') AS quien,
       a.tabla, a.campo, a.valor_anterior, a.valor_nuevo
  FROM auditoria a LEFT JOIN empleado e ON e.id_empleado = a.id_empleado
 WHERE a.tabla = 'PRODUCTO' AND a.campo = 'precio_venta'
 ORDER BY a.id_auditoria DESC FETCH FIRST 1 ROWS ONLY;

PROMPT
PROMPT === 3. CAMBIO DIRECTO EN LA BASE DE DATOS (sin pasar por el sistema) ===
BEGIN
  pkg_auditoria_int.fijar_actor(NULL);   -- simula una sesion de SQL Developer, sin empleado del sistema
END;
/
UPDATE producto SET precio_venta = 9.99 WHERE codigo = 'P010';

PROMPT --- Debe aparecer: quien = (directo en BD), 1.20 -> 9.99
SELECT TO_CHAR(a.fecha, 'HH24:MI:SS') AS hora,
       NVL(e.usuario, '(directo en BD)') AS quien,
       a.usuario_bd, a.campo, a.valor_anterior, a.valor_nuevo
  FROM auditoria a LEFT JOIN empleado e ON e.id_empleado = a.id_empleado
 WHERE a.tabla = 'PRODUCTO' AND a.campo = 'precio_venta'
 ORDER BY a.id_auditoria DESC FETCH FIRST 1 ROWS ONLY;

PROMPT
PROMPT === 4. CONSULTA DE AUDITORIA: solo el administrador ===
DECLARE
  v_vend NUMBER;
  v_adm  NUMBER;
  v_rc   SYS_REFCURSOR;
  v_fila NUMBER := 0;
  v_id   NUMBER; v_f TIMESTAMP; v_u VARCHAR2(100); v_n VARCHAR2(200); v_t VARCHAR2(30);
  v_ir   NUMBER; v_ref VARCHAR2(200); v_ac VARCHAR2(10); v_c VARCHAR2(40);
  v_va   VARCHAR2(400); v_vn VARCHAR2(400); v_o VARCHAR2(64); v_bd VARCHAR2(128);
BEGIN
  SELECT id_empleado INTO v_vend FROM empleado WHERE usuario = 'vendedor1';
  SELECT id_empleado INTO v_adm  FROM empleado WHERE usuario = 'admin';

  BEGIN
    pkg_auditoria.listar_cambios(v_vend, NULL, NULL, NULL, v_rc);
    DBMS_OUTPUT.PUT_LINE('ERROR: el vendedor pudo consultar la auditoria.');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Correcto, el vendedor fue rechazado: ' || SQLERRM);
  END;

  pkg_auditoria.listar_cambios(v_adm, TRUNC(SYSDATE), NULL, 'PRODUCTO', v_rc);
  LOOP
    FETCH v_rc INTO v_id, v_f, v_u, v_n, v_t, v_ir, v_ref, v_ac, v_c, v_va, v_vn, v_o, v_bd;
    EXIT WHEN v_rc%NOTFOUND;
    v_fila := v_fila + 1;
  END LOOP;
  CLOSE v_rc;
  DBMS_OUTPUT.PUT_LINE('El administrador ve ' || v_fila || ' cambio(s) de productos de hoy (debe ser 2 o mas).');
END;
/

ROLLBACK;
PROMPT === Pruebas terminadas (ROLLBACK aplicado a los cambios de productos) ===
