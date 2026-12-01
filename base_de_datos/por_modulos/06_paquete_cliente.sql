-- =====================================================================
-- Comercial Kevin - Sistema de Ventas v1
-- 06_paquete_cliente.sql
-- Paquete PKG_CLIENTE (CRUD de clientes)
-- Ejecutar con la conexion del usuario KEVIN usando F5
--
-- Permisos:
--   * Crear, editar y consultar clientes: cualquier empleado activo
--     (el vendedor necesita registrar clientes al momento de vender).
--   * Activar / desactivar clientes: solo ADMIN.
-- El tipo y numero de documento no se modifican una vez creado el cliente.
-- =====================================================================

CREATE OR REPLACE PACKAGE pkg_cliente AS
  PROCEDURE insertar (p_id_empleado      IN  NUMBER,
                      p_tipo_documento   IN  VARCHAR2,   -- DNI, RUC o CE
                      p_numero_documento IN  VARCHAR2,
                      p_nombre           IN  VARCHAR2,   -- nombre o razon social
                      p_telefono         IN  VARCHAR2,
                      p_direccion        IN  VARCHAR2,
                      p_id               OUT NUMBER);

  PROCEDURE actualizar (p_id_empleado IN NUMBER,
                        p_id          IN NUMBER,
                        p_nombre      IN VARCHAR2,
                        p_telefono    IN VARCHAR2,
                        p_direccion   IN VARCHAR2);

  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2);

  PROCEDURE listar (p_texto          IN  VARCHAR2,
                    p_tipo_documento IN  VARCHAR2,   -- NULL = todos
                    p_solo_activos   IN  VARCHAR2,   -- 'S' o 'N'
                    p_cursor         OUT SYS_REFCURSOR);

  -- Busqueda exacta (se usara en la pantalla de ventas)
  PROCEDURE obtener_por_documento (p_tipo_documento   IN  VARCHAR2,
                                   p_numero_documento IN  VARCHAR2,
                                   p_cursor           OUT SYS_REFCURSOR);
END pkg_cliente;
/

CREATE OR REPLACE PACKAGE BODY pkg_cliente AS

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

  PROCEDURE validar_documento (p_tipo VARCHAR2, p_numero VARCHAR2) IS
  BEGIN
    IF p_tipo IS NULL OR p_tipo NOT IN ('DNI', 'RUC', 'CE') THEN
      raise_application_error(-20040, 'Tipo de documento inválido: use DNI, RUC o CE.');
    END IF;

    IF p_tipo = 'DNI' AND (p_numero IS NULL OR NOT REGEXP_LIKE(p_numero, '^[0-9]{8}$')) THEN
      raise_application_error(-20041, 'El DNI debe tener 8 dígitos.');
    ELSIF p_tipo = 'RUC' AND (p_numero IS NULL OR NOT REGEXP_LIKE(p_numero, '^(10|15|17|20)[0-9]{9}$')) THEN
      raise_application_error(-20041, 'El RUC debe tener 11 dígitos y empezar con 10, 15, 17 o 20.');
    ELSIF p_tipo = 'CE' AND (p_numero IS NULL OR NOT REGEXP_LIKE(p_numero, '^[A-Za-z0-9]{9,12}$')) THEN
      raise_application_error(-20041, 'El carné de extranjería debe tener entre 9 y 12 letras o números.');
    END IF;
  END validar_documento;

  PROCEDURE validar_datos (p_nombre VARCHAR2, p_telefono VARCHAR2, p_direccion VARCHAR2) IS
  BEGIN
    IF TRIM(p_nombre) IS NULL OR LENGTH(TRIM(p_nombre)) > 150 THEN
      raise_application_error(-20042, 'El nombre o razón social es obligatorio (máximo 150 caracteres).');
    END IF;
    IF LENGTH(TRIM(p_telefono)) > 15 THEN
      raise_application_error(-20045, 'El teléfono admite como máximo 15 caracteres.');
    END IF;
    IF LENGTH(TRIM(p_direccion)) > 200 THEN
      raise_application_error(-20045, 'La dirección admite como máximo 200 caracteres.');
    END IF;
  END validar_datos;

  PROCEDURE insertar (p_id_empleado      IN  NUMBER,
                      p_tipo_documento   IN  VARCHAR2,
                      p_numero_documento IN  VARCHAR2,
                      p_nombre           IN  VARCHAR2,
                      p_telefono         IN  VARCHAR2,
                      p_direccion        IN  VARCHAR2,
                      p_id               OUT NUMBER) IS
    v_tipo   VARCHAR2(100) := UPPER(TRIM(p_tipo_documento));
    v_numero VARCHAR2(100) := UPPER(TRIM(p_numero_documento));
    v_n      NUMBER;
  BEGIN
    exigir_empleado(p_id_empleado);
    validar_documento(v_tipo, v_numero);
    validar_datos(p_nombre, p_telefono, p_direccion);

    SELECT COUNT(*) INTO v_n
      FROM cliente
     WHERE tipo_documento = v_tipo AND numero_documento = v_numero;
    IF v_n > 0 THEN
      raise_application_error(-20043, 'Ya existe un cliente con ' || v_tipo || ' ' || v_numero || '.');
    END IF;

    INSERT INTO cliente (tipo_documento, numero_documento, nombre_razon_social, telefono, direccion)
    VALUES (v_tipo, v_numero, TRIM(p_nombre), TRIM(p_telefono), TRIM(p_direccion))
    RETURNING id_cliente INTO p_id;
  END insertar;

  PROCEDURE actualizar (p_id_empleado IN NUMBER,
                        p_id          IN NUMBER,
                        p_nombre      IN VARCHAR2,
                        p_telefono    IN VARCHAR2,
                        p_direccion   IN VARCHAR2) IS
  BEGIN
    exigir_empleado(p_id_empleado);
    validar_datos(p_nombre, p_telefono, p_direccion);

    UPDATE cliente
       SET nombre_razon_social = TRIM(p_nombre),
           telefono            = TRIM(p_telefono),
           direccion           = TRIM(p_direccion)
     WHERE id_cliente = p_id;

    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20044, 'El cliente no existe.');
    END IF;
  END actualizar;

  PROCEDURE cambiar_estado (p_id_empleado IN NUMBER, p_id IN NUMBER, p_estado IN VARCHAR2) IS
  BEGIN
    pkg_seguridad.exigir_admin(p_id_empleado);

    IF p_estado IS NULL OR p_estado NOT IN ('A', 'I') THEN
      raise_application_error(-20024, 'Estado inválido: use A (activo) o I (inactivo).');
    END IF;

    UPDATE cliente SET estado = p_estado WHERE id_cliente = p_id;
    IF SQL%ROWCOUNT = 0 THEN
      raise_application_error(-20044, 'El cliente no existe.');
    END IF;
  END cambiar_estado;

  PROCEDURE listar (p_texto          IN  VARCHAR2,
                    p_tipo_documento IN  VARCHAR2,
                    p_solo_activos   IN  VARCHAR2,
                    p_cursor         OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT c.id_cliente,
             c.tipo_documento,
             c.numero_documento,
             c.nombre_razon_social,
             c.telefono,
             c.direccion,
             c.estado
        FROM cliente c
       WHERE (NVL(p_solo_activos, 'N') <> 'S' OR c.estado = 'A')
         AND (p_tipo_documento IS NULL OR c.tipo_documento = UPPER(TRIM(p_tipo_documento)))
         AND (p_texto IS NULL
              OR UPPER(c.nombre_razon_social) LIKE '%' || UPPER(TRIM(p_texto)) || '%'
              OR c.numero_documento LIKE '%' || UPPER(TRIM(p_texto)) || '%')
       ORDER BY c.nombre_razon_social;
  END listar;

  PROCEDURE obtener_por_documento (p_tipo_documento   IN  VARCHAR2,
                                   p_numero_documento IN  VARCHAR2,
                                   p_cursor           OUT SYS_REFCURSOR) IS
  BEGIN
    OPEN p_cursor FOR
      SELECT c.id_cliente,
             c.tipo_documento,
             c.numero_documento,
             c.nombre_razon_social,
             c.telefono,
             c.direccion,
             c.estado
        FROM cliente c
       WHERE c.tipo_documento   = UPPER(TRIM(p_tipo_documento))
         AND c.numero_documento = UPPER(TRIM(p_numero_documento));
  END obtener_por_documento;

END pkg_cliente;
/

-- Debe mostrar PACKAGE y PACKAGE BODY con estado VALID (si no: SHOW ERRORS)
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'PKG_CLIENTE'
 ORDER BY object_type;
