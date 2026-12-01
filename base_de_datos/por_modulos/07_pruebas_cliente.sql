-- =====================================================================
-- Comercial Kevin - Sistema de Ventas v1
-- 07_pruebas_cliente.sql
-- Ejecutar con la conexion del usuario KEVIN usando F5 (Run Script)
-- Los pasos "DEBE FALLAR" muestran un error ORA-200xx: es lo esperado.
-- Termina con ROLLBACK: no deja datos de prueba.
-- =====================================================================

VAR id_admin NUMBER
VAR id_vend  NUMBER
VAR nom      VARCHAR2(200)
VAR rol      VARCHAR2(10)
VAR id_cli   NUMBER
VAR id_tmp   NUMBER
VAR rc       REFCURSOR

EXEC pkg_seguridad.login('admin', 'admin123', :id_admin, :nom, :rol);
EXEC pkg_seguridad.login('vendedor1', 'ventas123', :id_vend, :nom, :rol);

PROMPT === 1. REGISTRAR CLIENTES (el vendedor SI puede) ===
EXEC pkg_cliente.insertar(:id_vend, 'dni', '12345678', 'Rosa Maria Flores Diaz', '987111222', 'Av. Brasil 100, Lima', :id_cli);
PRINT id_cli
EXEC pkg_cliente.insertar(:id_vend, 'RUC', '20601234567', 'Bodega El Sol E.I.R.L.', NULL, NULL, :id_tmp);

PROMPT --- DEBE FALLAR (ORA-20043): documento repetido
EXEC pkg_cliente.insertar(:id_vend, 'DNI', '12345678', 'Otra persona', NULL, NULL, :id_tmp);

PROMPT --- DEBE FALLAR (ORA-20041): DNI con 7 digitos
EXEC pkg_cliente.insertar(:id_vend, 'DNI', '1234567', 'Persona', NULL, NULL, :id_tmp);

PROMPT --- DEBE FALLAR (ORA-20041): RUC que no empieza con 10, 15, 17 o 20
EXEC pkg_cliente.insertar(:id_vend, 'RUC', '30601234567', 'Empresa', NULL, NULL, :id_tmp);

PROMPT --- DEBE FALLAR (ORA-20040): tipo de documento invalido
EXEC pkg_cliente.insertar(:id_vend, 'PAS', '12345678', 'Persona', NULL, NULL, :id_tmp);

PROMPT --- DEBE FALLAR (ORA-20042): nombre vacio
EXEC pkg_cliente.insertar(:id_vend, 'DNI', '87654321', '   ', NULL, NULL, :id_tmp);

PROMPT === 2. EDITAR ===
EXEC pkg_cliente.actualizar(:id_vend, :id_cli, 'Rosa María Flores Díaz', '999000111', 'Av. Brasil 200, Lima');

PROMPT === 3. CONSULTAR ===
PROMPT --- Busqueda por texto
EXEC pkg_cliente.listar('rosa', NULL, 'S', :rc);
PRINT rc

PROMPT --- Solo clientes con RUC
EXEC pkg_cliente.listar(NULL, 'RUC', 'S', :rc);
PRINT rc

PROMPT --- Busqueda exacta por documento
EXEC pkg_cliente.obtener_por_documento('DNI', '12345678', :rc);
PRINT rc

PROMPT === 4. DESACTIVAR ===
PROMPT --- DEBE FALLAR (ORA-20012): el vendedor no puede desactivar clientes
EXEC pkg_cliente.cambiar_estado(:id_vend, :id_cli, 'I');

EXEC pkg_cliente.cambiar_estado(:id_admin, :id_cli, 'I');
EXEC pkg_cliente.listar('rosa', NULL, 'S', :rc);
PRINT rc
EXEC pkg_cliente.listar('rosa', NULL, 'N', :rc);
PRINT rc

ROLLBACK;
PROMPT === Pruebas terminadas (ROLLBACK aplicado) ===
