-- =====================================================================
-- Comercial Kevin - Sistema de Ventas v1
-- 11_pruebas_empleado.sql
-- Ejecutar con la conexion del usuario KEVIN usando F5 (Run Script)
-- Los pasos "DEBE FALLAR" muestran un error ORA-200xx: es lo esperado.
-- Termina con ROLLBACK: no deja empleados de prueba.
-- =====================================================================

VAR id_admin NUMBER
VAR id_vend  NUMBER
VAR id_nuevo NUMBER
VAR id_tmp   NUMBER
VAR id_log   NUMBER
VAR nom      VARCHAR2(200)
VAR rol      VARCHAR2(10)
VAR rc       REFCURSOR

EXEC pkg_seguridad.login('admin', 'admin123', :id_admin, :nom, :rol);
EXEC pkg_seguridad.login('vendedor1', 'ventas123', :id_vend, :nom, :rol);

PROMPT === 1. CREAR EMPLEADO (solo ADMIN) ===
EXEC pkg_empleado.insertar(:id_admin, '42345678', 'Carla', 'Ruiz Soto', '999555666', 'CRuiz', 'clave123', 'vendedor', :id_nuevo);
PRINT id_nuevo

PROMPT --- El usuario se guarda en minusculas y la clave como hash:
SELECT usuario, rol, estado, LENGTH(clave_hash) AS largo_hash FROM empleado WHERE id_empleado = :id_nuevo;

PROMPT --- DEBE FALLAR (ORA-20012): el vendedor no puede crear empleados
EXEC pkg_empleado.insertar(:id_vend, '43456789', 'Otro', 'Empleado', NULL, 'otro.emp', 'clave123', 'VENDEDOR', :id_tmp);

PROMPT --- DEBE FALLAR (ORA-20075): DNI repetido
EXEC pkg_empleado.insertar(:id_admin, '42345678', 'Otra', 'Persona', NULL, 'otra.persona', 'clave123', 'VENDEDOR', :id_tmp);

PROMPT --- DEBE FALLAR (ORA-20076): usuario repetido
EXEC pkg_empleado.insertar(:id_admin, '43456789', 'Otra', 'Persona', NULL, 'cruiz', 'clave123', 'VENDEDOR', :id_tmp);

PROMPT --- DEBE FALLAR (ORA-20070): DNI invalido
EXEC pkg_empleado.insertar(:id_admin, '1234', 'Otra', 'Persona', NULL, 'otra.persona', 'clave123', 'VENDEDOR', :id_tmp);

PROMPT --- DEBE FALLAR (ORA-20072): usuario con espacios o simbolos
EXEC pkg_empleado.insertar(:id_admin, '43456789', 'Otra', 'Persona', NULL, 'otra persona!', 'clave123', 'VENDEDOR', :id_tmp);

PROMPT --- DEBE FALLAR (ORA-20073): contraseña muy corta
EXEC pkg_empleado.insertar(:id_admin, '43456789', 'Otra', 'Persona', NULL, 'otra.persona', '123', 'VENDEDOR', :id_tmp);

PROMPT --- DEBE FALLAR (ORA-20074): rol invalido
EXEC pkg_empleado.insertar(:id_admin, '43456789', 'Otra', 'Persona', NULL, 'otra.persona', 'clave123', 'GERENTE', :id_tmp);

PROMPT === 2. EL NUEVO EMPLEADO INICIA SESION ===
EXEC pkg_seguridad.login('cruiz', 'clave123', :id_log, :nom, :rol);
PRINT nom
PRINT rol

PROMPT === 3. EDITAR Y CAMBIAR ROL ===
EXEC pkg_empleado.actualizar(:id_admin, :id_nuevo, 'Carla Maria', 'Ruiz Soto', '988777666', 'ADMIN');
SELECT nombres, apellidos, telefono, rol FROM empleado WHERE id_empleado = :id_nuevo;

PROMPT --- DEBE FALLAR (ORA-20077): un admin no puede cambiar su propio rol
EXEC pkg_empleado.actualizar(:id_admin, :id_admin, 'Administrador', 'Principal', '999111222', 'VENDEDOR');

PROMPT === 4. DESACTIVAR ===
PROMPT --- DEBE FALLAR (ORA-20079): un admin no puede desactivar su propia cuenta
EXEC pkg_empleado.cambiar_estado(:id_admin, :id_admin, 'I');

EXEC pkg_empleado.cambiar_estado(:id_admin, :id_nuevo, 'I');

PROMPT --- DEBE FALLAR (ORA-20010): el empleado desactivado ya no puede entrar
EXEC pkg_seguridad.login('cruiz', 'clave123', :id_log, :nom, :rol);

EXEC pkg_empleado.cambiar_estado(:id_admin, :id_nuevo, 'A');

PROMPT === 5. CONTRASEÑAS ===
EXEC pkg_empleado.restablecer_clave(:id_admin, :id_nuevo, 'nueva456');
EXEC pkg_seguridad.login('cruiz', 'nueva456', :id_log, :nom, :rol);

PROMPT --- DEBE FALLAR (ORA-20080): contraseña actual incorrecta
EXEC pkg_empleado.cambiar_mi_clave(:id_nuevo, 'equivocada', 'otra789');

PROMPT --- DEBE FALLAR (ORA-20073): la nueva igual a la actual
EXEC pkg_empleado.cambiar_mi_clave(:id_nuevo, 'nueva456', 'nueva456');

EXEC pkg_empleado.cambiar_mi_clave(:id_nuevo, 'nueva456', 'otra789');
EXEC pkg_seguridad.login('cruiz', 'otra789', :id_log, :nom, :rol);

PROMPT === 6. LISTAR (solo ADMIN) ===
EXEC pkg_empleado.listar(:id_admin, NULL, NULL, 'N', :rc);
PRINT rc

EXEC pkg_empleado.listar(:id_admin, 'ruiz', 'ADMIN', 'S', :rc);
PRINT rc

PROMPT --- DEBE FALLAR (ORA-20012): el vendedor no puede listar empleados
EXEC pkg_empleado.listar(:id_vend, NULL, NULL, 'N', :rc);

ROLLBACK;
PROMPT === Pruebas terminadas (ROLLBACK aplicado) ===
