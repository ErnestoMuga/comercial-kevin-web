-- =====================================================================
-- Comercial Kevin - Sistema de Ventas v1
-- 02_tablas.sql
-- Ejecutar con la conexion del usuario KEVIN (XEPDB1) usando F5
-- Se puede volver a ejecutar: borra las tablas existentes y las recrea
-- =====================================================================

BEGIN
  FOR t IN (SELECT table_name
              FROM user_tables
             WHERE table_name IN ('MOVIMIENTO_STOCK','COMPROBANTE','SERIE_COMPROBANTE',
                                  'PAGO','DETALLE_VENTA','VENTA','EMPLEADO',
                                  'CLIENTE','PRODUCTO','CATEGORIA',
                                  'AUDITORIA','ACCESO_LOG','CAJA'))
  LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
  END LOOP;
END;
/

-- ---------------------------------------------------------------------
-- CATEGORIA
-- ---------------------------------------------------------------------
CREATE TABLE categoria (
  id_categoria  NUMBER GENERATED ALWAYS AS IDENTITY,
  nombre        VARCHAR2(60)  NOT NULL,
  estado        CHAR(1)       DEFAULT 'A' NOT NULL,
  CONSTRAINT pk_categoria        PRIMARY KEY (id_categoria),
  CONSTRAINT uq_categoria_nombre UNIQUE (nombre),
  CONSTRAINT ck_categoria_estado CHECK (estado IN ('A','I'))
);

-- ---------------------------------------------------------------------
-- PRODUCTO  (unidad_medida: UND = por unidad, KG = por peso)
-- ---------------------------------------------------------------------
CREATE TABLE producto (
  id_producto    NUMBER GENERATED ALWAYS AS IDENTITY,
  codigo         VARCHAR2(30)  NOT NULL,
  nombre         VARCHAR2(120) NOT NULL,
  id_categoria   NUMBER        NOT NULL,
  unidad_medida  VARCHAR2(3)   DEFAULT 'UND' NOT NULL,
  precio_venta   NUMBER(10,2)  NOT NULL,
  stock_actual   NUMBER(12,3)  DEFAULT 0 NOT NULL,
  stock_minimo   NUMBER(12,3)  DEFAULT 0 NOT NULL,
  estado         CHAR(1)       DEFAULT 'A' NOT NULL,
  CONSTRAINT pk_producto           PRIMARY KEY (id_producto),
  CONSTRAINT uq_producto_codigo    UNIQUE (codigo),
  CONSTRAINT fk_producto_categoria FOREIGN KEY (id_categoria) REFERENCES categoria (id_categoria),
  CONSTRAINT ck_producto_unidad    CHECK (unidad_medida IN ('UND','KG')),
  CONSTRAINT ck_producto_precio    CHECK (precio_venta > 0),
  CONSTRAINT ck_producto_stock     CHECK (stock_actual >= 0 AND stock_minimo >= 0),
  CONSTRAINT ck_producto_entero    CHECK (unidad_medida = 'KG' OR stock_actual = TRUNC(stock_actual)),
  CONSTRAINT ck_producto_estado    CHECK (estado IN ('A','I'))
);

-- ---------------------------------------------------------------------
-- CLIENTE  (siempre identificado: DNI, RUC o CE)
-- ---------------------------------------------------------------------
CREATE TABLE cliente (
  id_cliente          NUMBER GENERATED ALWAYS AS IDENTITY,
  tipo_documento      VARCHAR2(3)   NOT NULL,
  numero_documento    VARCHAR2(12)  NOT NULL,
  nombre_razon_social VARCHAR2(150) NOT NULL,
  telefono            VARCHAR2(15),
  direccion           VARCHAR2(200),
  estado              CHAR(1)       DEFAULT 'A' NOT NULL,
  CONSTRAINT pk_cliente        PRIMARY KEY (id_cliente),
  CONSTRAINT uq_cliente_doc    UNIQUE (tipo_documento, numero_documento),
  CONSTRAINT ck_cliente_tipo   CHECK (tipo_documento IN ('DNI','RUC','CE')),
  CONSTRAINT ck_cliente_numdoc CHECK (
       (tipo_documento = 'DNI' AND REGEXP_LIKE(numero_documento, '^[0-9]{8}$'))
    OR (tipo_documento = 'RUC' AND REGEXP_LIKE(numero_documento, '^[0-9]{11}$'))
    OR (tipo_documento = 'CE'  AND REGEXP_LIKE(numero_documento, '^[A-Za-z0-9]{9,12}$'))),
  CONSTRAINT ck_cliente_estado CHECK (estado IN ('A','I'))
);

-- ---------------------------------------------------------------------
-- EMPLEADO  (incluye el acceso al sistema; la clave se guarda como hash SHA-256)
-- ---------------------------------------------------------------------
CREATE TABLE empleado (
  id_empleado  NUMBER GENERATED ALWAYS AS IDENTITY,
  dni          CHAR(8)      NOT NULL,
  nombres      VARCHAR2(80) NOT NULL,
  apellidos    VARCHAR2(80) NOT NULL,
  telefono     VARCHAR2(15),
  usuario      VARCHAR2(30) NOT NULL,
  clave_hash   VARCHAR2(64) NOT NULL,
  rol          VARCHAR2(10) NOT NULL,
  estado       CHAR(1)      DEFAULT 'A' NOT NULL,
  CONSTRAINT pk_empleado         PRIMARY KEY (id_empleado),
  CONSTRAINT uq_empleado_dni     UNIQUE (dni),
  CONSTRAINT uq_empleado_usuario UNIQUE (usuario),
  CONSTRAINT ck_empleado_dni     CHECK (REGEXP_LIKE(dni, '^[0-9]{8}$')),
  CONSTRAINT ck_empleado_rol     CHECK (rol IN ('ADMIN','VENDEDOR')),
  CONSTRAINT ck_empleado_estado  CHECK (estado IN ('A','I'))
);

-- ---------------------------------------------------------------------
-- VENTA  (precios con IGV incluido: total = subtotal (base) + igv)
-- ---------------------------------------------------------------------
CREATE TABLE venta (
  id_venta           NUMBER GENERATED ALWAYS AS IDENTITY,
  fecha_venta        TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  id_cliente         NUMBER        NOT NULL,
  id_empleado        NUMBER        NOT NULL,
  subtotal           NUMBER(12,2)  DEFAULT 0 NOT NULL,
  igv                NUMBER(12,2)  DEFAULT 0 NOT NULL,
  total              NUMBER(12,2)  DEFAULT 0 NOT NULL,
  estado             VARCHAR2(10)  DEFAULT 'EMITIDA' NOT NULL,
  fecha_anulacion    TIMESTAMP,
  id_empleado_anula  NUMBER,
  motivo_anulacion   VARCHAR2(200),
  CONSTRAINT pk_venta          PRIMARY KEY (id_venta),
  CONSTRAINT fk_venta_cliente  FOREIGN KEY (id_cliente)        REFERENCES cliente (id_cliente),
  CONSTRAINT fk_venta_empleado FOREIGN KEY (id_empleado)       REFERENCES empleado (id_empleado),
  CONSTRAINT fk_venta_anula    FOREIGN KEY (id_empleado_anula) REFERENCES empleado (id_empleado),
  CONSTRAINT ck_venta_estado   CHECK (estado IN ('EMITIDA','ANULADA')),
  CONSTRAINT ck_venta_montos   CHECK (subtotal >= 0 AND igv >= 0 AND total = subtotal + igv)
);

-- ---------------------------------------------------------------------
-- DETALLE_VENTA  (cantidad admite decimales para productos por peso)
-- ---------------------------------------------------------------------
CREATE TABLE detalle_venta (
  id_detalle       NUMBER GENERATED ALWAYS AS IDENTITY,
  id_venta         NUMBER       NOT NULL,
  id_producto      NUMBER       NOT NULL,
  cantidad         NUMBER(10,3) NOT NULL,
  precio_unitario  NUMBER(10,2) NOT NULL,
  subtotal         NUMBER(12,2) NOT NULL,
  CONSTRAINT pk_detalle_venta      PRIMARY KEY (id_detalle),
  CONSTRAINT uq_detalle_venta_prod UNIQUE (id_venta, id_producto),
  CONSTRAINT fk_detalle_venta      FOREIGN KEY (id_venta)    REFERENCES venta (id_venta),
  CONSTRAINT fk_detalle_producto   FOREIGN KEY (id_producto) REFERENCES producto (id_producto),
  CONSTRAINT ck_detalle_cantidad   CHECK (cantidad > 0),
  CONSTRAINT ck_detalle_precio     CHECK (precio_unitario > 0),
  CONSTRAINT ck_detalle_subtotal   CHECK (subtotal >= 0)
);

-- ---------------------------------------------------------------------
-- PAGO  (un solo medio de pago por venta, elegido por el cliente)
-- ---------------------------------------------------------------------
CREATE TABLE pago (
  id_pago         NUMBER GENERATED ALWAYS AS IDENTITY,
  id_venta        NUMBER        NOT NULL,
  medio_pago      VARCHAR2(15)  NOT NULL,
  monto_recibido  NUMBER(12,2)  NOT NULL,
  vuelto          NUMBER(12,2)  DEFAULT 0 NOT NULL,
  fecha_pago      TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  estado          VARCHAR2(10)  DEFAULT 'REGISTRADO' NOT NULL,
  CONSTRAINT pk_pago        PRIMARY KEY (id_pago),
  CONSTRAINT uq_pago_venta  UNIQUE (id_venta),
  CONSTRAINT fk_pago_venta  FOREIGN KEY (id_venta) REFERENCES venta (id_venta),
  CONSTRAINT ck_pago_medio  CHECK (medio_pago IN ('EFECTIVO','TARJETA','YAPE_PLIN','TRANSFERENCIA')),
  CONSTRAINT ck_pago_montos CHECK (monto_recibido > 0 AND vuelto >= 0),
  CONSTRAINT ck_pago_estado CHECK (estado IN ('REGISTRADO','ANULADO'))
);

-- ---------------------------------------------------------------------
-- SERIE_COMPROBANTE  (correlativo por tipo de comprobante)
-- ---------------------------------------------------------------------
CREATE TABLE serie_comprobante (
  tipo           VARCHAR2(10) NOT NULL,
  serie          CHAR(4)      NOT NULL,
  ultimo_numero  NUMBER(8)    DEFAULT 0 NOT NULL,
  CONSTRAINT pk_serie_comprobante PRIMARY KEY (tipo),
  CONSTRAINT ck_serie_tipo        CHECK (tipo IN ('BOLETA','FACTURA')),
  CONSTRAINT ck_serie_formato     CHECK ((tipo = 'BOLETA'  AND serie LIKE 'B%')
                                      OR (tipo = 'FACTURA' AND serie LIKE 'F%'))
);

-- ---------------------------------------------------------------------
-- COMPROBANTE  (boleta o factura de cada venta)
-- ---------------------------------------------------------------------
CREATE TABLE comprobante (
  id_comprobante  NUMBER GENERATED ALWAYS AS IDENTITY,
  id_venta        NUMBER       NOT NULL,
  tipo            VARCHAR2(10) NOT NULL,
  serie           CHAR(4)      NOT NULL,
  numero          NUMBER(8)    NOT NULL,
  fecha_emision   TIMESTAMP    DEFAULT SYSTIMESTAMP NOT NULL,
  estado          VARCHAR2(10) DEFAULT 'EMITIDO' NOT NULL,
  CONSTRAINT pk_comprobante        PRIMARY KEY (id_comprobante),
  CONSTRAINT uq_comprobante_venta  UNIQUE (id_venta),
  CONSTRAINT uq_comprobante_numero UNIQUE (tipo, serie, numero),
  CONSTRAINT fk_comprobante_venta  FOREIGN KEY (id_venta) REFERENCES venta (id_venta),
  CONSTRAINT ck_comprobante_tipo   CHECK (tipo IN ('BOLETA','FACTURA')),
  CONSTRAINT ck_comprobante_estado CHECK (estado IN ('EMITIDO','ANULADO'))
);

-- ---------------------------------------------------------------------
-- MOVIMIENTO_STOCK  (cantidad con signo: ingresos +, salidas -)
-- ---------------------------------------------------------------------
CREATE TABLE movimiento_stock (
  id_movimiento     NUMBER GENERATED ALWAYS AS IDENTITY,
  id_producto       NUMBER        NOT NULL,
  fecha_mov         TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  tipo              VARCHAR2(15)  NOT NULL,
  cantidad          NUMBER(12,3)  NOT NULL,
  stock_resultante  NUMBER(12,3)  NOT NULL,
  id_venta          NUMBER,
  id_empleado       NUMBER        NOT NULL,
  observacion       VARCHAR2(200),
  CONSTRAINT pk_movimiento_stock PRIMARY KEY (id_movimiento),
  CONSTRAINT fk_mov_producto     FOREIGN KEY (id_producto) REFERENCES producto (id_producto),
  CONSTRAINT fk_mov_venta        FOREIGN KEY (id_venta)    REFERENCES venta (id_venta),
  CONSTRAINT fk_mov_empleado     FOREIGN KEY (id_empleado) REFERENCES empleado (id_empleado),
  CONSTRAINT ck_mov_tipo         CHECK (tipo IN ('INGRESO','SALIDA_VENTA','AJUSTE','ANULACION')),
  CONSTRAINT ck_mov_cantidad     CHECK (cantidad <> 0),
  CONSTRAINT ck_mov_signo        CHECK ((tipo IN ('INGRESO','ANULACION') AND cantidad > 0)
                                     OR (tipo = 'SALIDA_VENTA' AND cantidad < 0)
                                     OR  tipo = 'AJUSTE')
);

-- ---------------------------------------------------------------------
-- INDICES de apoyo para consultas frecuentes
-- ---------------------------------------------------------------------
CREATE INDEX ix_producto_categoria ON producto (id_categoria);
CREATE INDEX ix_producto_nombre    ON producto (nombre);
CREATE INDEX ix_cliente_nombre     ON cliente (nombre_razon_social);
CREATE INDEX ix_venta_fecha        ON venta (fecha_venta);
CREATE INDEX ix_venta_cliente      ON venta (id_cliente);
CREATE INDEX ix_venta_empleado     ON venta (id_empleado);
CREATE INDEX ix_detalle_producto   ON detalle_venta (id_producto);
CREATE INDEX ix_mov_producto       ON movimiento_stock (id_producto);
CREATE INDEX ix_mov_venta          ON movimiento_stock (id_venta);
