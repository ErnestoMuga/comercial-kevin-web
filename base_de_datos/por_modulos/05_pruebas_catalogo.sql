-- =====================================================================
-- Comercial Kevin - Sistema de Ventas v1
-- 05_pruebas_catalogo.sql
-- Ejecutar con la conexion del usuario KEVIN usando F5 (Run Script)
-- Los pasos marcados "DEBE FALLAR" muestran un error ORA-200xx: es lo esperado.
-- Al final hay un ROLLBACK: las pruebas no dejan datos en la base.
-- =====================================================================

VAR id_admin NUMBER
VAR id_vend  NUMBER
VAR nom      VARCHAR2(200)
VAR rol      VARCHAR2(10)
VAR id_cat   NUMBER
VAR id_cat2  NUMBER
VAR id_prod  NUMBER
VAR id_prod2 NUMBER
VAR rc       REFCURSOR

PROMPT === 1. LOGIN ===
EXEC pkg_seguridad.login('admin', 'admin123', :id_admin, :nom, :rol);
PRINT id_admin
PRINT nom
PRINT rol

EXEC pkg_seguridad.login('vendedor1', 'ventas123', :id_vend, :nom, :rol);
PRINT id_vend
PRINT rol

PROMPT --- DEBE FALLAR (ORA-20010): clave incorrecta
EXEC pkg_seguridad.login('admin', 'clave_mala', :id_admin, :nom, :rol);

PROMPT === 2. CATEGORIAS ===
EXEC pkg_categoria.insertar(:id_admin, 'Snacks', :id_cat);
PRINT id_cat

PROMPT --- DEBE FALLAR (ORA-20021): nombre repetido (sin importar mayusculas)
EXEC pkg_categoria.insertar(:id_admin, 'SNACKS', :id_cat2);

PROMPT --- DEBE FALLAR (ORA-20012): el vendedor no puede crear categorias
EXEC pkg_categoria.insertar(:id_vend, 'Otra', :id_cat2);

EXEC pkg_categoria.listar(NULL, 'S', :rc);
PRINT rc

PROMPT === 3. PRODUCTOS ===
EXEC pkg_producto.insertar(:id_admin, 'p011', 'Galleta soda', :id_cat, 'UND', 1.50, 12, :id_prod);
PRINT id_prod

PROMPT --- DEBE FALLAR (ORA-20035): codigo repetido
EXEC pkg_producto.insertar(:id_admin, 'P011', 'Otra galleta', :id_cat, 'UND', 2.00, 5, :id_prod2);

PROMPT --- DEBE FALLAR (ORA-20031): precio en cero
EXEC pkg_producto.insertar(:id_admin, 'P012', 'Producto sin precio', :id_cat, 'UND', 0, 5, :id_prod2);

PROMPT --- DEBE FALLAR (ORA-20036): unidad invalida
EXEC pkg_producto.insertar(:id_admin, 'P013', 'Producto raro', :id_cat, 'LT', 3.00, 5, :id_prod2);

PROMPT === 4. INGRESO DE STOCK ===
EXEC pkg_producto.registrar_ingreso(:id_admin, :id_prod, 48, 'Compra inicial');

PROMPT --- DEBE FALLAR (ORA-20038): decimal en producto por unidad
EXEC pkg_producto.registrar_ingreso(:id_admin, :id_prod, 2.5, NULL);

PROMPT --- Producto por peso: SI admite decimales (arroz a granel P001)
EXEC pkg_producto.listar('P001', NULL, 'S', :rc);
PRINT rc

PROMPT === 5. ACTUALIZAR Y CONSULTAR ===
EXEC pkg_producto.actualizar(:id_admin, :id_prod, 'Galleta soda paquete x6', :id_cat, 1.80, 10);
EXEC pkg_producto.listar('galleta', NULL, 'S', :rc);
PRINT rc

PROMPT --- Movimientos del producto nuevo
SELECT id_movimiento, tipo, cantidad, stock_resultante, observacion
  FROM movimiento_stock
 WHERE id_producto = :id_prod;

PROMPT === 6. DESACTIVAR ===
PROMPT --- DEBE FALLAR (ORA-20023): la categoria aun tiene un producto activo
EXEC pkg_categoria.cambiar_estado(:id_admin, :id_cat, 'I');

EXEC pkg_producto.cambiar_estado(:id_admin, :id_prod, 'I');
EXEC pkg_categoria.cambiar_estado(:id_admin, :id_cat, 'I');
EXEC pkg_categoria.listar(NULL, 'N', :rc);
PRINT rc

-- Deshace todo lo anterior
ROLLBACK;
PROMPT === Pruebas terminadas (ROLLBACK aplicado) ===
