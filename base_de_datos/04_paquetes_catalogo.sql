-- =====================================================================
-- Comercial Kevin - Sistema de Ventas v1
-- 04_paquetes_catalogo.sql
-- Paquetes: PKG_SEGURIDAD (login), PKG_CATEGORIA y PKG_PRODUCTO
-- Ejecutar con la conexion del usuario KEVIN usando F5
-- REQUISITO: haber ejecutado antes 13_auditoria_acceso.sql (el login usa PKG_AUDITORIA_INT).
--
-- Convenciones:
--  * Los procedimientos NO hacen COMMIT: lo hace Java (o tu en SQL Developer).
--    Si un procedimiento falla, sus cambios se deshacen solos.
--  * Los errores de negocio se lanzan con RAISE_APPLICATION_ERROR (-20010 a -20039),
--    Java los recibe como SQLException con el mensaje listo para mostrar.
--  * p_id_empleado es el empleado que tiene la sesion iniciada.
--  * Las consultas devuelven un SYS_REFCURSOR (OUT) que Java lee como ResultSet.
-- =====================================================================

-- =====================================================================
-- PKG_SEGURIDAD
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_seguridad AS
  PROCEDURE login (p_usuario     IN  VARCHAR2,
                   p_clave       IN  VARCHAR2,
                   p_id_empleado OUT NUMBER,
                   p_nombre      OUT VARCHAR2,
                   p_rol         OUT VARCHAR2);

  PROCEDURE exigir_admin (p_id_empleado IN NUMBER);
END pkg_seguridad;
/

CREATE OR REPLACE PACKAGE BODY pkg_seguridad AS

  -- Inicio de sesion con control de intentos fallidos:
  --   * 5 contraseñas incorrectas seguidas bloquean la cuenta 15 minutos
  --     (ver PKG_AUDITORIA_INT.C_MAX_INTENTOS y C_MINUTOS_BLOQUEO).
  --   * Cada intento (exitoso o no) queda en la tabla ACCESO_LOG.
  --   * El contador se guarda con transaccion autonoma, para que no se pierda
  --     cuando la aplicacion hace ROLLBACK por el error.
  PROCEDURE login (p_usuario     IN  VARCHAR2,
                   p_clave       IN  VARCHAR2,
                   p_id_empleado OUT NUMBER,
                   p_nombre      OUT VARCHAR2,
                   p_rol         OUT VARCHAR2) IS
    v_usuario  VARCHAR2(60) := SUBSTR(TRIM(p_usuario), 1, 60);
    v_id       empleado.id_empleado%TYPE;
    v_nombre   VARCHAR2(200);
    v_rol      empleado.rol%TYPE;
    v_clave    empleado.clave_hash%TYPE;
    v_estado   empleado.estado%TYPE;
    v_bloq     empleado.bloqueado_hasta%TYPE;
    v_hash     VARCHAR2(64);
    v_bloqueado VARCHAR2(1);
    v_minutos  NUMBER;
  BEGIN
    pkg_auditoria_int.fijar_actor(NULL);   -- aun no hay empleado identificado

    SELECT RAWTOHEX(STANDARD_HASH(p_clave, 'SHA256')) INTO v_hash FROM dual;

    BEGIN
      SELECT id_empleado, nombres || ' ' || apellidos, rol, clave_hash, estado, bloqueado_hasta
        INTO v_id, v_nombre, v_rol, v_clave, v_estado, v_bloq
        FROM empleado
       WHERE usuario = v_usuario;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        pkg_auditoria_int.registrar_acceso(v_usuario, NULL, 'USUARIO_INEXISTENTE');
        raise_application_error(-20010, 'Usuario o contraseña incorrectos, o usuario inactivo.');
    END;

    IF v_estado <> 'A' THEN
      pkg_auditoria_int.registrar_acceso(v_usuario, v_id, 'USUARIO_INACTIVO');
      raise_application_error(-20010, 'Usuario o contraseña incorrectos, o usuario inactivo.');
    END IF;

    IF v_bloq IS NOT NULL AND v_bloq > LOCALTIMESTAMP THEN
      v_minutos := CEIL((CAST(v_bloq AS DATE) - CAST(LOCALTIMESTAMP AS DATE)) * 1440);
      pkg_auditoria_int.registrar_acceso(v_usuario, v_id, 'CUENTA_BLOQUEADA');
      raise_application_error(-20011, 'La cuenta está bloqueada por intentos fallidos. Intenta de nuevo en '
                                      || GREATEST(v_minutos, 1) || ' minuto(s) o pide a un administrador que la desbloquee.');
    END IF;

    IF v_hash IS NULL OR v_hash <> v_clave THEN
      pkg_auditoria_int.fallo_clave(v_usuario, v_id, v_bloqueado);
      IF v_bloqueado = 'S' THEN
        raise_application_error(-20011, 'Demasiados intentos fallidos: la cuenta se bloqueó por '
                                        || pkg_auditoria_int.c_minutos_bloqueo || ' minutos.');
      END IF;
      raise_application_error(-20010, 'Usuario o contraseña incorrectos, o usuario inactivo.');
    END IF;

    pkg_auditoria_int.acceso_exitoso(v_usuario, v_id);
    p_id_empleado := v_id;
    p_nombre      := v_nombre;
    p_rol         := v_rol;
  END login;

  PROCEDURE exigir_admin (p_id_empleado IN NUMBER) IS
    v_rol empleado.rol%TYPE;
  BEGIN
    SELECT rol INTO v_rol
      FROM empleado
     WHERE id_empleado = p_id_empleado
       AND estado = 'A';

    IF v_rol <> 'ADMIN' THEN
      raise_application_error(-20012, 'Solo el administrador puede realizar esta operación.');
    END IF;
    pkg_auditoria_int.fijar_actor(p_id_empleado);   -- la auditoria sabra quien hizo el cambio
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      raise_application_error(-20012, 'Empleado no válido o inactivo.');
  END exigir_admin;

END pkg_seguridad;
/

-- =====================================================================
-- PKG_CATEGORIA
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_categoria AS
  PROCEDURE insertar (p_id_empleado IN NUMBER, p_nombre IN VARCHAR2, p_id OUT NUMBER);

  PROCEDURE actualizar (p_id_empleado IN NUMBER, p_id IN NUMBER, p_nombre IN VARCHAR2);

  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2);

  PROCEDURE listar (p_texto IN VARCHAR2, p_solo_activos IN VARCHAR2, p_cursor OUT SYS_REFCURSOR);
END pkg_categoria;
/

CREATE OR REPLACE PACKAGE BODY pkg_categoria AS

  FUNCTION nombre_existe (p_nombre VARCHAR2, p_id_excluir NUMBER) RETURN BOOLEAN IS
    v_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n
      FROM categoria
     WHERE UPPER(nombre) = UPPER(p_nombre)
       AND (p_id_excluir IS NULL OR id_categoria <> p_id_excluir);
    RETURN v_n > 0;
  END nombre_existe;

  PROCEDURE insertar (p_id_empleado IN NUMBER, p_nombre IN VARCHAR2, p_id OUT NUMBER) IS
    v_nombre VARCHAR2(200) := TRIM(p_nombre);
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF v_nombre IS NULL OR LENGTH(v_nombre) > 60 THEN
      raise_application_error(-20020, 'El nombre de la categoría es obligatorio (máximo 60 caracteres).');
    END IF;
    IF nombre_existe(v_nombre, NULL) THEN
      raise_application_error(-20021, 'Ya existe una categoría con ese nombre.');
    END IF;

    INSERT INTO categoria (nombre) VALUES (v_nombre)
    RETURNING id_categoria INTO p_id;
  END insertar;

  PROCEDURE actualizar (p_id_empleado IN NUMBER, p_id IN NUMBER, p_nombre IN VARCHAR2) IS
    v_nombre VARCHAR2(200) := TRIM(p_nombre);
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF v_nombre IS NULL OR LENGTH(v_nombre) > 60 THEN
      raise_application_error(-20020, 'El nombre de la categoría es obligatorio (máximo 60 caracteres).');
    END IF;
    IF nombre_existe(v_nombre, p_id) THEN
      raise_application_error(-20021, 'Ya existe una categoría con ese nombre.');
    END IF;

    UPDATE categoria SET nombre = v_nombre WHERE id_categoria = p_id;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20022, 'La categoría no existe.');
    END IF;
  END actualizar;

  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2) IS
    v_activos NUMBER;
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF p_estado IS NULL OR p_estado NOT IN ('A', 'I') THEN
      raise_application_error(-20024, 'Estado inválido: use A (activo) o I (inactivo).');
    END IF;

    IF p_estado = 'I' THEN
      SELECT COUNT(*) INTO v_activos
        FROM producto
       WHERE id_categoria = p_id AND estado = 'A';
      IF v_activos > 0 THEN
        raise_application_error(-20023, 'No se puede desactivar: la categoría tiene productos activos.');
      END IF;
    END IF;

    UPDATE categoria SET estado = p_estado WHERE id_categoria = p_id;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20022, 'La categoría no existe.');
    END IF;
  END cambiar_estado;

  PROCEDURE listar (p_texto IN VARCHAR2, p_solo_activos IN VARCHAR2, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT c.id_categoria,
             c.nombre,
             c.estado,
             (SELECT COUNT(*) FROM producto p
               WHERE p.id_categoria = c.id_categoria AND p.estado = 'A') AS productos_activos
        FROM categoria c
       WHERE (NVL(p_solo_activos, 'N') <> 'S' OR c.estado = 'A')
         AND (p_texto IS NULL OR UPPER(c.nombre) LIKE '%' || UPPER(TRIM(p_texto)) || '%')
       ORDER BY c.nombre;
  END listar;

END pkg_categoria;
/

-- =====================================================================
-- PKG_PRODUCTO
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_producto AS
  PROCEDURE insertar (p_id_empleado  IN  NUMBER,
                      p_codigo       IN  VARCHAR2,
                      p_nombre       IN  VARCHAR2,
                      p_id_categoria IN  NUMBER,
                      p_unidad       IN  VARCHAR2,   -- 'UND' o 'KG'
                      p_precio       IN  NUMBER,
                      p_stock_minimo IN  NUMBER,
                      p_id           OUT NUMBER);

  PROCEDURE actualizar (p_id_empleado  IN NUMBER,
                        p_id           IN NUMBER,
                        p_nombre       IN VARCHAR2,
                        p_id_categoria IN NUMBER,
                        p_precio       IN NUMBER,
                        p_stock_minimo IN NUMBER);

  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2);

  PROCEDURE registrar_ingreso (p_id_empleado IN NUMBER,
                               p_id          IN NUMBER,
                               p_cantidad    IN NUMBER,
                               p_observacion IN VARCHAR2);

  PROCEDURE listar (p_texto        IN  VARCHAR2,
                    p_id_categoria IN  NUMBER,
                    p_solo_activos IN  VARCHAR2,
                    p_cursor       OUT SYS_REFCURSOR);

  PROCEDURE obtener (p_id IN NUMBER, p_cursor OUT SYS_REFCURSOR);
END pkg_producto;
/

CREATE OR REPLACE PACKAGE BODY pkg_producto AS

  -- Validaciones comunes a insertar y actualizar
  PROCEDURE validar_datos (p_nombre       VARCHAR2,
                           p_id_categoria NUMBER,
                           p_unidad       VARCHAR2,
                           p_precio       NUMBER,
                           p_stock_minimo NUMBER) IS
    v_cat NUMBER;
  BEGIN
    IF TRIM(p_nombre) IS NULL OR LENGTH(TRIM(p_nombre)) > 120 THEN
      raise_application_error(-20030, 'El nombre del producto es obligatorio (máximo 120 caracteres).');
    END IF;
    IF p_precio IS NULL OR p_precio <= 0 THEN
      raise_application_error(-20031, 'El precio de venta debe ser mayor a 0.');
    END IF;
    IF p_stock_minimo IS NULL OR p_stock_minimo < 0 THEN
      raise_application_error(-20032, 'El stock mínimo no puede ser negativo.');
    END IF;
    IF p_unidad = 'UND' AND p_stock_minimo <> TRUNC(p_stock_minimo) THEN
      raise_application_error(-20032, 'Los productos por unidad solo admiten stock mínimo entero.');
    END IF;

    SELECT COUNT(*) INTO v_cat
      FROM categoria
     WHERE id_categoria = p_id_categoria AND estado = 'A';
    IF v_cat = 0 THEN
      raise_application_error(-20033, 'La categoría no existe o está inactiva.');
    END IF;
  END validar_datos;

  PROCEDURE insertar (p_id_empleado  IN  NUMBER,
                      p_codigo       IN  VARCHAR2,
                      p_nombre       IN  VARCHAR2,
                      p_id_categoria IN  NUMBER,
                      p_unidad       IN  VARCHAR2,
                      p_precio       IN  NUMBER,
                      p_stock_minimo IN  NUMBER,
                      p_id           OUT NUMBER) IS
    v_codigo VARCHAR2(200) := UPPER(TRIM(p_codigo));
    v_unidad VARCHAR2(20)  := UPPER(TRIM(p_unidad));
    v_n      NUMBER;
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF v_codigo IS NULL OR LENGTH(v_codigo) > 30 THEN
      raise_application_error(-20034, 'El código es obligatorio (máximo 30 caracteres).');
    END IF;
    IF v_unidad IS NULL OR v_unidad NOT IN ('UND', 'KG') THEN
      raise_application_error(-20036, 'Unidad de medida inválida: use UND (unidad) o KG (peso).');
    END IF;

    validar_datos(p_nombre, p_id_categoria, v_unidad, p_precio, p_stock_minimo);

    SELECT COUNT(*) INTO v_n FROM producto WHERE codigo = v_codigo;
    IF v_n > 0 THEN
      raise_application_error(-20035, 'Ya existe un producto con el código ' || v_codigo || '.');
    END IF;

    -- El stock inicial siempre es 0: se carga con registrar_ingreso
    INSERT INTO producto (codigo, nombre, id_categoria, unidad_medida, precio_venta, stock_actual, stock_minimo)
    VALUES (v_codigo, TRIM(p_nombre), p_id_categoria, v_unidad,
            ROUND(p_precio, 2), 0, ROUND(p_stock_minimo, 3))
    RETURNING id_producto INTO p_id;
  END insertar;

  PROCEDURE actualizar (p_id_empleado  IN NUMBER,
                        p_id           IN NUMBER,
                        p_nombre       IN VARCHAR2,
                        p_id_categoria IN NUMBER,
                        p_precio       IN NUMBER,
                        p_stock_minimo IN NUMBER) IS
    v_unidad producto.unidad_medida%TYPE;
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    BEGIN
      SELECT unidad_medida INTO v_unidad FROM producto WHERE id_producto = p_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20037, 'El producto no existe.');
    END;

    validar_datos(p_nombre, p_id_categoria, v_unidad, p_precio, p_stock_minimo);

    -- El código y la unidad de medida no se modifican una vez creado el producto
    UPDATE producto
       SET nombre       = TRIM(p_nombre),
           id_categoria = p_id_categoria,
           precio_venta = ROUND(p_precio, 2),
           stock_minimo = ROUND(p_stock_minimo, 3)
     WHERE id_producto = p_id;
  END actualizar;

  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2) IS
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF p_estado IS NULL OR p_estado NOT IN ('A', 'I') THEN
      raise_application_error(-20024, 'Estado inválido: use A (activo) o I (inactivo).');
    END IF;

    UPDATE producto SET estado = p_estado WHERE id_producto = p_id;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20037, 'El producto no existe.');
    END IF;
  END cambiar_estado;

  PROCEDURE registrar_ingreso (p_id_empleado IN NUMBER,
                               p_id          IN NUMBER,
                               p_cantidad    IN NUMBER,
                               p_observacion IN VARCHAR2) IS
    v_unidad producto.unidad_medida%TYPE;
    v_stock  producto.stock_actual%TYPE;
    v_estado producto.estado%TYPE;
    v_cant   NUMBER;
    v_nuevo  NUMBER;
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    -- Bloquea la fila del producto mientras se actualiza el stock
    BEGIN
      SELECT unidad_medida, stock_actual, estado
        INTO v_unidad, v_stock, v_estado
        FROM producto
       WHERE id_producto = p_id
         FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        raise_application_error(-20037, 'El producto no existe.');
    END;

    IF v_estado <> 'A' THEN
      raise_application_error(-20039, 'El producto está inactivo.');
    END IF;

    v_cant := ROUND(p_cantidad, 3);
    IF v_cant IS NULL OR v_cant <= 0 THEN
      raise_application_error(-20038, 'La cantidad debe ser mayor a 0.');
    END IF;
    IF v_unidad = 'UND' AND v_cant <> TRUNC(v_cant) THEN
      raise_application_error(-20038, 'Los productos por unidad solo admiten cantidades enteras.');
    END IF;

    v_nuevo := v_stock + v_cant;

    UPDATE producto SET stock_actual = v_nuevo WHERE id_producto = p_id;

    INSERT INTO movimiento_stock (id_producto, tipo, cantidad, stock_resultante, id_empleado, observacion)
    VALUES (p_id, 'INGRESO', v_cant, v_nuevo, p_id_empleado,
            SUBSTR(NVL(TRIM(p_observacion), 'Ingreso manual'), 1, 200));
  END registrar_ingreso;

  PROCEDURE listar (p_texto        IN  VARCHAR2,
                    p_id_categoria IN  NUMBER,
                    p_solo_activos IN  VARCHAR2,
                    p_cursor       OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT p.id_producto,
             p.codigo,
             p.nombre,
             p.id_categoria,
             c.nombre AS categoria,
             p.unidad_medida,
             p.precio_venta,
             p.stock_actual,
             p.stock_minimo,
             CASE WHEN p.stock_actual <= p.stock_minimo THEN 'S' ELSE 'N' END AS bajo_stock,
             p.estado
        FROM producto p
        JOIN categoria c ON c.id_categoria = p.id_categoria
       WHERE (NVL(p_solo_activos, 'N') <> 'S' OR p.estado = 'A')
         AND (p_id_categoria IS NULL OR p.id_categoria = p_id_categoria)
         AND (p_texto IS NULL
              OR UPPER(p.nombre) LIKE '%' || UPPER(TRIM(p_texto)) || '%'
              OR UPPER(p.codigo) LIKE '%' || UPPER(TRIM(p_texto)) || '%')
       ORDER BY p.nombre;
  END listar;

  PROCEDURE obtener (p_id IN NUMBER, p_cursor OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT p.id_producto,
             p.codigo,
             p.nombre,
             p.id_categoria,
             c.nombre AS categoria,
             p.unidad_medida,
             p.precio_venta,
             p.stock_actual,
             p.stock_minimo,
             CASE WHEN p.stock_actual <= p.stock_minimo THEN 'S' ELSE 'N' END AS bajo_stock,
             p.estado
        FROM producto p
        JOIN categoria c ON c.id_categoria = p.id_categoria
       WHERE p.id_producto = p_id;
  END obtener;

END pkg_producto;
/

-- Si algun paquete queda con errores, ejecuta:  SHOW ERRORS
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name IN ('PKG_SEGURIDAD', 'PKG_CATEGORIA', 'PKG_PRODUCTO')
 ORDER BY object_name, object_type;
