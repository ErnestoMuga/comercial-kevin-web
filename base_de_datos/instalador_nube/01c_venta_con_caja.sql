-- =====================================================================
-- Comercial Kevin - Sistema de Ventas v1
-- 08_paquete_venta.sql
-- Paquete PKG_VENTA: registrar, anular y consultar ventas
-- Ejecutar con la conexion del usuario KEVIN usando F5
-- ORDEN: despues de 15_caja_reportes.sql (la venta ahora guarda la caja en la que se hizo).
--
-- Como se registra una venta (todo dentro de UNA transaccion, la controla Java):
--     1) crear        -> cabecera de la venta con el cliente y la CAJA ABIERTA del vendedor
--                        (sin caja abierta no se puede vender)
--     2) agregar_item -> una llamada por producto (valida y descuenta stock)
--     3) finalizar    -> calcula IGV y total, registra el pago y emite el comprobante
--   Si cualquier paso falla, Java hace ROLLBACK y no queda nada guardado.
--
-- Reglas:
--   * Vender: cualquier empleado activo.  Anular: solo ADMIN.
--   * Precios con IGV incluido (18%):  igv = total / 1.18 * 0.18,  subtotal = total - igv
--   * Factura: solo a clientes con RUC.  Boleta: a cualquier cliente.
--   * Pago en efectivo: se valida el monto recibido y se calcula el vuelto.
--     Otros medios (tarjeta, Yape/Plin, transferencia): se cobra el total exacto.
--   * Un VENDEDOR solo ve sus propias ventas; el ADMIN ve todas.
--   * El comprobante (ticket) lo arma Oracle con el procedimiento TICKET.
-- =====================================================================

CREATE OR REPLACE PACKAGE pkg_venta AS

  -- Requiere una caja ABIERTA del empleado (p_id_caja). Sin caja abierta no se puede vender.
  PROCEDURE crear (p_id_empleado IN NUMBER, p_id_cliente IN NUMBER, p_id_caja IN NUMBER, p_id OUT NUMBER);

  PROCEDURE agregar_item (p_id_empleado IN NUMBER,
                          p_id_venta    IN NUMBER,
                          p_id_producto IN NUMBER,
                          p_cantidad    IN NUMBER);

  PROCEDURE finalizar (p_id_empleado     IN  NUMBER,
                       p_id_venta        IN  NUMBER,
                       p_tipo_comprobante IN VARCHAR2,   -- BOLETA o FACTURA
                       p_medio_pago      IN  VARCHAR2,   -- EFECTIVO, TARJETA, YAPE_PLIN, TRANSFERENCIA
                       p_monto_recibido  IN  NUMBER,     -- solo se usa en EFECTIVO
                       p_serie           OUT VARCHAR2,
                       p_numero          OUT NUMBER,
                       p_total           OUT NUMBER);

  PROCEDURE anular (p_id_empleado IN NUMBER, p_id_venta IN NUMBER, p_motivo IN VARCHAR2);

  PROCEDURE listar (p_id_empleado IN  NUMBER,
                    p_desde       IN  DATE,
                    p_hasta       IN  DATE,
                    p_estado      IN  VARCHAR2,   -- EMITIDA, ANULADA o NULL (todas)
                    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE cabecera (p_id_venta IN NUMBER, p_cursor OUT SYS_REFCURSOR);

  PROCEDURE detalle (p_id_venta IN NUMBER, p_cursor OUT SYS_REFCURSOR);

  -- Comprobante en formato ticket (44 columnas). Lo arma Oracle; la aplicacion solo lo muestra.
  -- Un VENDEDOR solo puede ver los tickets de sus propias ventas; el ADMIN, todos.
  PROCEDURE ticket (p_id_empleado IN NUMBER, p_id_venta IN NUMBER, p_texto OUT CLOB);

END pkg_venta;
/

CREATE OR REPLACE PACKAGE BODY pkg_venta AS

  -- ------------------------------------------------------------------
  -- Utilidades privadas
  -- ------------------------------------------------------------------
  PROCEDURE exigir_empleado (p_id_empleado NUMBER) IS
    v_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n
      FROM empleado
     WHERE id_empleado = p_id_empleado AND estado = 'A';
    IF v_n = 0 THEN
      raise_application_error(-20012, 'Empleado no válido o inactivo.');
    END IF;
    pkg_auditoria_int.fijar_actor(p_id_empleado);   -- la auditoria sabra quien hizo el cambio
  END exigir_empleado;

  -- Bloquea la venta y verifica que aun se pueda modificar (no finalizada ni anulada)
  PROCEDURE validar_venta_abierta (p_id_venta NUMBER) IS
    v_estado venta.estado%TYPE;
    v_n      NUMBER;
  BEGIN
    BEGIN
      SELECT estado INTO v_estado
        FROM venta
       WHERE id_venta = p_id_venta
         FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20050, 'La venta no existe.');
    END;

    SELECT COUNT(*) INTO v_n FROM comprobante WHERE id_venta = p_id_venta;
    IF v_estado <> 'EMITIDA' OR v_n > 0 THEN
      raise_application_error(-20050, 'La venta ya fue finalizada y no admite cambios.');
    END IF;

    -- La caja de la venta debe seguir abierta
    SELECT COUNT(*) INTO v_n
      FROM venta v JOIN caja c ON c.id_caja = v.id_caja
     WHERE v.id_venta = p_id_venta AND c.estado <> 'ABIERTA';
    IF v_n > 0 THEN
      raise_application_error(-20095, 'La caja de esta venta ya está cerrada.');
    END IF;
  END validar_venta_abierta;

  -- Numero sin ceros sobrantes: 97.500 -> 97.5   100 -> 100
  FUNCTION fmt (p_n NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN RTRIM(TO_CHAR(p_n, 'FM999999990.999'), '.');
  END fmt;

  -- ------------------------------------------------------------------
  -- 1) Crear la cabecera
  -- ------------------------------------------------------------------
  PROCEDURE crear (p_id_empleado IN NUMBER, p_id_cliente IN NUMBER, p_id_caja IN NUMBER, p_id OUT NUMBER) IS
    v_n NUMBER;
  BEGIN
    exigir_empleado(p_id_empleado);

    SELECT COUNT(*) INTO v_n
      FROM caja
     WHERE id_caja = p_id_caja AND id_empleado = p_id_empleado AND estado = 'ABIERTA';
    IF v_n = 0 THEN
      raise_application_error(-20095, 'Para vender debes tener tu caja abierta. Ábrela en "Mi caja".');
    END IF;

    SELECT COUNT(*) INTO v_n
      FROM cliente
     WHERE id_cliente = p_id_cliente AND estado = 'A';
    IF v_n = 0 THEN
      raise_application_error(-20058, 'El cliente no existe o está inactivo.');
    END IF;

    INSERT INTO venta (id_cliente, id_empleado, id_caja)
    VALUES (p_id_cliente, p_id_empleado, p_id_caja)
    RETURNING id_venta INTO p_id;
  END crear;

  -- ------------------------------------------------------------------
  -- 2) Agregar un producto: valida, guarda el detalle y descuenta el stock
  -- ------------------------------------------------------------------
  PROCEDURE agregar_item (p_id_empleado IN NUMBER,
                          p_id_venta    IN NUMBER,
                          p_id_producto IN NUMBER,
                          p_cantidad    IN NUMBER) IS
    v_nombre producto.nombre%TYPE;
    v_unidad producto.unidad_medida%TYPE;
    v_precio producto.precio_venta%TYPE;
    v_stock  producto.stock_actual%TYPE;
    v_estado producto.estado%TYPE;
    v_cant   NUMBER;
    v_nuevo  NUMBER;
    v_n      NUMBER;
  BEGIN
    exigir_empleado(p_id_empleado);
    validar_venta_abierta(p_id_venta);

    -- Bloquea la fila del producto mientras se descuenta el stock
    BEGIN
      SELECT nombre, unidad_medida, precio_venta, stock_actual, estado
        INTO v_nombre, v_unidad, v_precio, v_stock, v_estado
        FROM producto
       WHERE id_producto = p_id_producto
         FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20037, 'El producto no existe.');
    END;

    IF v_estado <> 'A' THEN
      raise_application_error(-20039, 'El producto "' || v_nombre || '" está inactivo.');
    END IF;

    v_cant := ROUND(p_cantidad, 3);
    IF v_cant IS NULL OR v_cant <= 0 THEN
      raise_application_error(-20051, 'La cantidad debe ser mayor a 0.');
    END IF;
    IF v_unidad = 'UND' AND v_cant <> TRUNC(v_cant) THEN
      raise_application_error(-20051, 'El producto "' || v_nombre || '" se vende por unidad: la cantidad debe ser entera.');
    END IF;

    SELECT COUNT(*) INTO v_n
      FROM detalle_venta
     WHERE id_venta = p_id_venta AND id_producto = p_id_producto;
    IF v_n > 0 THEN
      raise_application_error(-20059, 'El producto "' || v_nombre || '" ya está en la venta.');
    END IF;

    IF v_stock < v_cant THEN
      raise_application_error(-20052, 'Stock insuficiente de "' || v_nombre || '": disponible ' || fmt(v_stock) || '.');
    END IF;

    v_nuevo := v_stock - v_cant;

    INSERT INTO detalle_venta (id_venta, id_producto, cantidad, precio_unitario, subtotal)
    VALUES (p_id_venta, p_id_producto, v_cant, v_precio, ROUND(v_cant * v_precio, 2));

    UPDATE producto SET stock_actual = v_nuevo WHERE id_producto = p_id_producto;

    INSERT INTO movimiento_stock (id_producto, tipo, cantidad, stock_resultante, id_venta, id_empleado, observacion)
    VALUES (p_id_producto, 'SALIDA_VENTA', -v_cant, v_nuevo, p_id_venta, p_id_empleado, 'Venta #' || p_id_venta);
  END agregar_item;

  -- ------------------------------------------------------------------
  -- 3) Finalizar: totales, pago y comprobante
  -- ------------------------------------------------------------------
  PROCEDURE finalizar (p_id_empleado      IN  NUMBER,
                       p_id_venta         IN  NUMBER,
                       p_tipo_comprobante IN  VARCHAR2,
                       p_medio_pago       IN  VARCHAR2,
                       p_monto_recibido   IN  NUMBER,
                       p_serie            OUT VARCHAR2,
                       p_numero           OUT NUMBER,
                       p_total            OUT NUMBER) IS
    v_tipo     VARCHAR2(50) := UPPER(TRIM(p_tipo_comprobante));
    v_medio    VARCHAR2(50) := UPPER(TRIM(p_medio_pago));
    v_items    NUMBER;
    v_total    NUMBER;
    v_igv      NUMBER;
    v_subtotal NUMBER;
    v_doc      cliente.tipo_documento%TYPE;
    v_monto    NUMBER;
    v_vuelto   NUMBER;
  BEGIN
    exigir_empleado(p_id_empleado);
    validar_venta_abierta(p_id_venta);

    IF v_tipo IS NULL OR v_tipo NOT IN ('BOLETA', 'FACTURA') THEN
      raise_application_error(-20055, 'Tipo de comprobante inválido: use BOLETA o FACTURA.');
    END IF;
    IF v_medio IS NULL OR v_medio NOT IN ('EFECTIVO', 'TARJETA', 'YAPE_PLIN', 'TRANSFERENCIA') THEN
      raise_application_error(-20055, 'Medio de pago inválido.');
    END IF;

    SELECT COUNT(*), NVL(SUM(subtotal), 0)
      INTO v_items, v_total
      FROM detalle_venta
     WHERE id_venta = p_id_venta;
    IF v_items = 0 THEN
      raise_application_error(-20053, 'La venta no tiene productos.');
    END IF;

    SELECT c.tipo_documento INTO v_doc
      FROM venta v
      JOIN cliente c ON c.id_cliente = v.id_cliente
     WHERE v.id_venta = p_id_venta;
    IF v_tipo = 'FACTURA' AND v_doc <> 'RUC' THEN
      raise_application_error(-20054, 'La factura solo se emite a clientes con RUC. Use boleta para este cliente.');
    END IF;

    -- Precios con IGV incluido
    v_igv      := ROUND(v_total / 1.18 * 0.18, 2);
    v_subtotal := v_total - v_igv;

    IF v_medio = 'EFECTIVO' THEN
      IF p_monto_recibido IS NULL OR p_monto_recibido < v_total THEN
        raise_application_error(-20056, 'El monto recibido (S/ ' || TO_CHAR(NVL(p_monto_recibido, 0), 'FM999990.00')
                                        || ') es menor al total (S/ ' || TO_CHAR(v_total, 'FM999990.00') || ').');
      END IF;
      v_monto  := ROUND(p_monto_recibido, 2);
      v_vuelto := v_monto - v_total;
    ELSE
      v_monto  := v_total;
      v_vuelto := 0;
    END IF;

    INSERT INTO pago (id_venta, medio_pago, monto_recibido, vuelto)
    VALUES (p_id_venta, v_medio, v_monto, v_vuelto);

    -- El UPDATE bloquea la serie hasta el COMMIT: evita numeros repetidos
    UPDATE serie_comprobante
       SET ultimo_numero = ultimo_numero + 1
     WHERE tipo = v_tipo
    RETURNING serie, ultimo_numero INTO p_serie, p_numero;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20055, 'No hay una serie configurada para ' || v_tipo || '.');
    END IF;

    INSERT INTO comprobante (id_venta, tipo, serie, numero)
    VALUES (p_id_venta, v_tipo, p_serie, p_numero);

    UPDATE venta
       SET subtotal = v_subtotal,
           igv      = v_igv,
           total    = v_total
     WHERE id_venta = p_id_venta;

    p_total := v_total;
  END finalizar;

  -- ------------------------------------------------------------------
  -- Anular: devuelve el stock y marca venta, pago y comprobante como anulados
  -- ------------------------------------------------------------------
  PROCEDURE anular (p_id_empleado IN NUMBER, p_id_venta IN NUMBER, p_motivo IN VARCHAR2) IS
    v_estado venta.estado%TYPE;
    v_motivo VARCHAR2(500) := TRIM(p_motivo);
    v_stock  producto.stock_actual%TYPE;
    v_nuevo  NUMBER;
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF v_motivo IS NULL OR LENGTH(v_motivo) > 200 THEN
      raise_application_error(-20060, 'El motivo de anulación es obligatorio (máximo 200 caracteres).');
    END IF;

    BEGIN
      SELECT estado INTO v_estado
        FROM venta
       WHERE id_venta = p_id_venta
         FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20050, 'La venta no existe.');
    END;

    IF v_estado = 'ANULADA' THEN
      raise_application_error(-20057, 'La venta ya está anulada.');
    END IF;

    -- Se recorren los productos en orden de id para evitar bloqueos cruzados
    FOR d IN (SELECT id_producto, cantidad
                FROM detalle_venta
               WHERE id_venta = p_id_venta
               ORDER BY id_producto)
    LOOP
      SELECT stock_actual INTO v_stock
        FROM producto
       WHERE id_producto = d.id_producto
         FOR UPDATE;

      v_nuevo := v_stock + d.cantidad;

      UPDATE producto SET stock_actual = v_nuevo WHERE id_producto = d.id_producto;

      INSERT INTO movimiento_stock (id_producto, tipo, cantidad, stock_resultante, id_venta, id_empleado, observacion)
      VALUES (d.id_producto, 'ANULACION', d.cantidad, v_nuevo, p_id_venta, p_id_empleado,
              'Anulación de venta #' || p_id_venta);
    END LOOP;

    UPDATE venta
       SET estado            = 'ANULADA',
           fecha_anulacion   = CAST(SYSTIMESTAMP AT TIME ZONE 'America/Lima' AS TIMESTAMP),
           id_empleado_anula = p_id_empleado,
           motivo_anulacion  = v_motivo
     WHERE id_venta = p_id_venta;

    UPDATE comprobante SET estado = 'ANULADO'  WHERE id_venta = p_id_venta;
    UPDATE pago        SET estado = 'ANULADO'  WHERE id_venta = p_id_venta;
  END anular;

  -- ------------------------------------------------------------------
  -- Consultas
  -- ------------------------------------------------------------------
  PROCEDURE listar (p_id_empleado IN  NUMBER,
                    p_desde       IN  DATE,
                    p_hasta       IN  DATE,
                    p_estado      IN  VARCHAR2,
                    p_cursor      OUT SYS_REFCURSOR) IS
    v_rol empleado.rol%TYPE;
  BEGIN
    BEGIN
      SELECT rol INTO v_rol
        FROM empleado
       WHERE id_empleado = p_id_empleado AND estado = 'A';
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20012, 'Empleado no válido o inactivo.');
    END;

    OPEN p_cursor FOR
      SELECT v.id_venta,
             v.fecha_venta,
             cp.tipo                                    AS tipo_comprobante,
             cp.serie || '-' || LPAD(cp.numero, 8, '0') AS comprobante,
             c.nombre_razon_social                      AS cliente,
             e.nombres || ' ' || e.apellidos            AS vendedor,
             v.total,
             pg.medio_pago,
             v.estado
        FROM venta v
        JOIN cliente  c  ON c.id_cliente  = v.id_cliente
        JOIN empleado e  ON e.id_empleado = v.id_empleado
        JOIN comprobante cp ON cp.id_venta = v.id_venta
        LEFT JOIN pago pg   ON pg.id_venta = v.id_venta
       WHERE (p_desde  IS NULL OR v.fecha_venta >= TRUNC(p_desde))
         AND (p_hasta  IS NULL OR v.fecha_venta <  TRUNC(p_hasta) + 1)
         AND (p_estado IS NULL OR v.estado = p_estado)
         AND (v_rol = 'ADMIN' OR v.id_empleado = p_id_empleado)
       ORDER BY v.fecha_venta DESC;
  END listar;

  PROCEDURE cabecera (p_id_venta IN NUMBER, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT v.id_venta,
             v.fecha_venta,
             cp.tipo                          AS tipo_comprobante,
             cp.serie,
             cp.numero,
             c.tipo_documento,
             c.numero_documento,
             c.nombre_razon_social            AS cliente,
             c.direccion,
             e.nombres || ' ' || e.apellidos  AS vendedor,
             v.subtotal,
             v.igv,
             v.total,
             pg.medio_pago,
             pg.monto_recibido,
             pg.vuelto,
             v.estado,
             v.motivo_anulacion
        FROM venta v
        JOIN cliente  c  ON c.id_cliente  = v.id_cliente
        JOIN empleado e  ON e.id_empleado = v.id_empleado
        JOIN comprobante cp ON cp.id_venta = v.id_venta
        LEFT JOIN pago pg   ON pg.id_venta = v.id_venta
       WHERE v.id_venta = p_id_venta;
  END cabecera;

  PROCEDURE detalle (p_id_venta IN NUMBER, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT p.codigo,
             p.nombre,
             p.unidad_medida,
             d.cantidad,
             d.precio_unitario,
             d.subtotal
        FROM detalle_venta d
        JOIN producto p ON p.id_producto = d.id_producto
       WHERE d.id_venta = p_id_venta
       ORDER BY d.id_detalle;
  END detalle;

  -- ------------------------------------------------------------------
  -- Ticket: el comprobante se arma completo dentro de Oracle
  -- ------------------------------------------------------------------
  PROCEDURE ticket (p_id_empleado IN NUMBER, p_id_venta IN NUMBER, p_texto OUT CLOB) IS
    c_ancho CONSTANT PLS_INTEGER  := 44;
    c_nl    CONSTANT VARCHAR2(1)  := CHR(10);
    c_raya  CONSTANT VARCHAR2(44) := RPAD('-', 44, '-');

    v_rol empleado.rol%TYPE;

    CURSOR c_cab IS
      SELECT v.id_empleado, v.fecha_venta, v.estado, v.motivo_anulacion,
             v.subtotal, v.igv, v.total,
             cp.tipo AS tipo_comprobante, cp.serie, cp.numero,
             c.tipo_documento, c.numero_documento, c.nombre_razon_social AS cliente, c.direccion,
             e.nombres || ' ' || e.apellidos AS vendedor,
             pg.medio_pago, pg.monto_recibido, pg.vuelto
        FROM venta v
        JOIN cliente  c  ON c.id_cliente  = v.id_cliente
        JOIN empleado e  ON e.id_empleado = v.id_empleado
        JOIN comprobante cp ON cp.id_venta = v.id_venta
        LEFT JOIN pago pg   ON pg.id_venta = v.id_venta
       WHERE v.id_venta = p_id_venta;
    r c_cab%ROWTYPE;

    -- Formatos con separador decimal fijo (punto), sin depender de la configuracion regional
    FUNCTION dinero (p_n NUMBER) RETURN VARCHAR2 IS
    BEGIN
      RETURN TO_CHAR(p_n, 'FM999999990.00', 'NLS_NUMERIC_CHARACTERS=''.,''');
    END dinero;

    FUNCTION cant (p_n NUMBER) RETURN VARCHAR2 IS
    BEGIN
      RETURN RTRIM(TO_CHAR(p_n, 'FM999999990.999', 'NLS_NUMERIC_CHARACTERS=''.,'''), '.');
    END cant;

    FUNCTION cortar (p_s VARCHAR2, p_max PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
      RETURN SUBSTR(p_s, 1, p_max);
    END cortar;

    PROCEDURE linea (p_s VARCHAR2) IS
      v_s VARCHAR2(400) := p_s || c_nl;
    BEGIN
      DBMS_LOB.WRITEAPPEND(p_texto, LENGTH(v_s), v_s);
    END linea;

    PROCEDURE centro (p_s VARCHAR2) IS
    BEGIN
      linea(LPAD(' ', GREATEST(0, TRUNC((c_ancho - LENGTH(p_s)) / 2))) || p_s);
    END centro;

    PROCEDURE par (p_etiqueta VARCHAR2, p_valor VARCHAR2) IS
    BEGIN
      linea(RPAD(p_etiqueta, c_ancho - 12) || LPAD(p_valor, 12));
    END par;

  BEGIN
    BEGIN
      SELECT rol INTO v_rol
        FROM empleado
       WHERE id_empleado = p_id_empleado AND estado = 'A';
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20012, 'Empleado no válido o inactivo.');
    END;

    OPEN c_cab;
    FETCH c_cab INTO r;
    IF c_cab%NOTFOUND THEN
      CLOSE c_cab;
      raise_application_error(-20050, 'La venta no existe o aún no tiene comprobante.');
    END IF;
    CLOSE c_cab;

    IF v_rol <> 'ADMIN' AND r.id_empleado <> p_id_empleado THEN
      raise_application_error(-20012, 'No tiene permiso para ver el comprobante de otro vendedor.');
    END IF;

    DBMS_LOB.CREATETEMPORARY(p_texto, TRUE);

    centro('COMERCIAL KEVIN');
    centro(CASE r.tipo_comprobante WHEN 'BOLETA' THEN 'BOLETA DE VENTA' ELSE 'FACTURA' END);
    centro(r.serie || '-' || LPAD(r.numero, 8, '0'));
    IF r.estado = 'ANULADA' THEN
      centro('*** ANULADO ***');
    END IF;
    linea(c_raya);

    linea(RPAD('Fecha:', 11)   || TO_CHAR(r.fecha_venta, 'DD/MM/YYYY HH24:MI'));
    linea(RPAD('Cliente:', 11) || cortar(r.cliente, c_ancho - 11));
    linea(RPAD(r.tipo_documento || ':', 11) || r.numero_documento);
    IF r.tipo_comprobante = 'FACTURA' AND r.direccion IS NOT NULL THEN
      linea(RPAD('Dirección:', 11) || cortar(r.direccion, c_ancho - 11));
    END IF;
    linea(RPAD('Atendió:', 11) || cortar(r.vendedor, c_ancho - 11));
    linea(c_raya);

    FOR it IN (SELECT p.nombre, p.unidad_medida, d.cantidad, d.precio_unitario, d.subtotal
                 FROM detalle_venta d
                 JOIN producto p ON p.id_producto = d.id_producto
                WHERE d.id_venta = p_id_venta
                ORDER BY d.id_detalle)
    LOOP
      linea(cortar(it.nombre, c_ancho));
      par('  ' || cant(it.cantidad) || CASE it.unidad_medida WHEN 'KG' THEN ' kg' ELSE ' und' END
          || ' x ' || dinero(it.precio_unitario),
          dinero(it.subtotal));
    END LOOP;
    linea(c_raya);

    par('Subtotal (base imponible):', dinero(r.subtotal));
    par('IGV (18%):', dinero(r.igv));
    par('TOTAL S/', dinero(r.total));
    linea(c_raya);

    linea(RPAD('Pago:', 11) || CASE r.medio_pago
                                 WHEN 'EFECTIVO'      THEN 'Efectivo'
                                 WHEN 'TARJETA'       THEN 'Tarjeta'
                                 WHEN 'YAPE_PLIN'     THEN 'Yape / Plin'
                                 WHEN 'TRANSFERENCIA' THEN 'Transferencia'
                                 ELSE r.medio_pago
                               END);
    IF r.medio_pago = 'EFECTIVO' THEN
      par('Recibido:', dinero(r.monto_recibido));
      par('Vuelto:', dinero(r.vuelto));
    END IF;

    IF r.estado = 'ANULADA' AND r.motivo_anulacion IS NOT NULL THEN
      linea(c_raya);
      linea('Motivo de anulación:');
      linea(cortar(r.motivo_anulacion, c_ancho));
    END IF;

    linea(c_raya);
    centro('¡Gracias por su compra!');
    centro('Comprobante interno del sistema');
  END ticket;

END pkg_venta;
/

-- Debe mostrar PACKAGE y PACKAGE BODY con estado VALID (si no: SHOW ERRORS)
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'PKG_VENTA'
 ORDER BY object_type;
