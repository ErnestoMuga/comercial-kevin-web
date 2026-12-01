-- =====================================================================
-- Comercial Kevin - Sistema de Ventas v1
-- 03_datos.sql
-- Ejecutar con la conexion del usuario KEVIN despues de 02_tablas.sql (F5)
-- Si ves caracteres raros en las tildes: Tools > Preferences > Environment >
-- Encoding = UTF-8, y vuelve a abrir el archivo.
-- =====================================================================

-- CATEGORIAS
INSERT INTO categoria (nombre) VALUES ('Abarrotes');
INSERT INTO categoria (nombre) VALUES ('Bebidas');
INSERT INTO categoria (nombre) VALUES ('Limpieza');
INSERT INTO categoria (nombre) VALUES ('Ferretería');
INSERT INTO categoria (nombre) VALUES ('Librería');

-- PRODUCTOS (KG = por peso / granel, UND = por unidad)
INSERT INTO producto (codigo, nombre, id_categoria, unidad_medida, precio_venta, stock_actual, stock_minimo)
VALUES ('P001', 'Arroz costeño a granel', (SELECT id_categoria FROM categoria WHERE nombre = 'Abarrotes'), 'KG', 4.20, 100, 20);
INSERT INTO producto (codigo, nombre, id_categoria, unidad_medida, precio_venta, stock_actual, stock_minimo)
VALUES ('P002', 'Azúcar rubia a granel', (SELECT id_categoria FROM categoria WHERE nombre = 'Abarrotes'), 'KG', 3.80, 80, 15);
INSERT INTO producto (codigo, nombre, id_categoria, unidad_medida, precio_venta, stock_actual, stock_minimo)
VALUES ('P003', 'Aceite vegetal 1 L', (SELECT id_categoria FROM categoria WHERE nombre = 'Abarrotes'), 'UND', 9.50, 40, 10);
INSERT INTO producto (codigo, nombre, id_categoria, unidad_medida, precio_venta, stock_actual, stock_minimo)
VALUES ('P004', 'Leche evaporada lata 400 g', (SELECT id_categoria FROM categoria WHERE nombre = 'Abarrotes'), 'UND', 4.30, 60, 12);
INSERT INTO producto (codigo, nombre, id_categoria, unidad_medida, precio_venta, stock_actual, stock_minimo)
VALUES ('P005', 'Gaseosa 1.5 L', (SELECT id_categoria FROM categoria WHERE nombre = 'Bebidas'), 'UND', 7.50, 36, 8);
INSERT INTO producto (codigo, nombre, id_categoria, unidad_medida, precio_venta, stock_actual, stock_minimo)
VALUES ('P006', 'Detergente 800 g', (SELECT id_categoria FROM categoria WHERE nombre = 'Limpieza'), 'UND', 12.90, 25, 6);
INSERT INTO producto (codigo, nombre, id_categoria, unidad_medida, precio_venta, stock_actual, stock_minimo)
VALUES ('P007', 'Martillo 16 oz', (SELECT id_categoria FROM categoria WHERE nombre = 'Ferretería'), 'UND', 28.00, 10, 3);
INSERT INTO producto (codigo, nombre, id_categoria, unidad_medida, precio_venta, stock_actual, stock_minimo)
VALUES ('P008', 'Clavos 2 pulgadas a granel', (SELECT id_categoria FROM categoria WHERE nombre = 'Ferretería'), 'KG', 9.00, 15, 3);
INSERT INTO producto (codigo, nombre, id_categoria, unidad_medida, precio_venta, stock_actual, stock_minimo)
VALUES ('P009', 'Cuaderno A4 100 hojas', (SELECT id_categoria FROM categoria WHERE nombre = 'Librería'), 'UND', 5.50, 50, 10);
INSERT INTO producto (codigo, nombre, id_categoria, unidad_medida, precio_venta, stock_actual, stock_minimo)
VALUES ('P010', 'Lapicero azul', (SELECT id_categoria FROM categoria WHERE nombre = 'Librería'), 'UND', 1.00, 120, 20);

-- CLIENTES
INSERT INTO cliente (tipo_documento, numero_documento, nombre_razon_social, telefono, direccion)
VALUES ('DNI', '45871236', 'Juan Carlos Pérez Quispe', '987654321', 'Av. Los Olivos 123, Lima');
INSERT INTO cliente (tipo_documento, numero_documento, nombre_razon_social, telefono, direccion)
VALUES ('DNI', '70234589', 'María Elena Rojas Salazar', '956123478', 'Jr. Las Flores 456, Lima');
INSERT INTO cliente (tipo_documento, numero_documento, nombre_razon_social, telefono, direccion)
VALUES ('RUC', '20512345678', 'Distribuidora Andina S.A.C.', '014567890', 'Av. Industrial 890, Lima');
INSERT INTO cliente (tipo_documento, numero_documento, nombre_razon_social, telefono, direccion)
VALUES ('CE', '001234567', 'Luis Fernando García Torres', '945781236', 'Calle Los Pinos 77, Lima');

-- EMPLEADOS (claves de prueba: admin123 y ventas123, guardadas como hash SHA-256)
INSERT INTO empleado (dni, nombres, apellidos, telefono, usuario, clave_hash, rol)
VALUES ('40123456', 'Administrador', 'Principal', '999111222', 'admin',
        RAWTOHEX(STANDARD_HASH('admin123', 'SHA256')), 'ADMIN');
INSERT INTO empleado (dni, nombres, apellidos, telefono, usuario, clave_hash, rol)
VALUES ('41234567', 'Vendedor', 'Uno', '999333444', 'vendedor1',
        RAWTOHEX(STANDARD_HASH('ventas123', 'SHA256')), 'VENDEDOR');

-- SERIES DE COMPROBANTES
INSERT INTO serie_comprobante (tipo, serie, ultimo_numero) VALUES ('BOLETA',  'B001', 0);
INSERT INTO serie_comprobante (tipo, serie, ultimo_numero) VALUES ('FACTURA', 'F001', 0);

-- STOCK INICIAL: un movimiento de INGRESO por cada producto cargado
INSERT INTO movimiento_stock (id_producto, tipo, cantidad, stock_resultante, id_empleado, observacion)
SELECT p.id_producto, 'INGRESO', p.stock_actual, p.stock_actual,
       (SELECT id_empleado FROM empleado WHERE usuario = 'admin'),
       'Stock inicial'
  FROM producto p;

COMMIT;

-- VERIFICACION RAPIDA (deben salir 5, 10, 4, 2, 2 y 10)
SELECT (SELECT COUNT(*) FROM categoria)         AS categorias,
       (SELECT COUNT(*) FROM producto)          AS productos,
       (SELECT COUNT(*) FROM cliente)           AS clientes,
       (SELECT COUNT(*) FROM empleado)          AS empleados,
       (SELECT COUNT(*) FROM serie_comprobante) AS series,
       (SELECT COUNT(*) FROM movimiento_stock)  AS movimientos
  FROM dual;
