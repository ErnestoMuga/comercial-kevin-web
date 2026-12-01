-- =====================================================================
-- Comercial Kevin - Respaldos
-- 01_preparar_respaldos.sql   (ejecutar UNA vez)
-- Conexion: SYSTEM, servicio XEPDB1 (no XE). Ejecutar con F5.
-- Antes: crear la carpeta C:\respaldos_kevin en el servidor.
-- =====================================================================
CREATE OR REPLACE DIRECTORY resp_kevin AS 'C:\respaldos_kevin';
GRANT READ, WRITE ON DIRECTORY resp_kevin TO kevin;
GRANT DATAPUMP_EXP_FULL_DATABASE TO kevin;
GRANT DATAPUMP_IMP_FULL_DATABASE TO kevin;
SELECT directory_name, directory_path FROM dba_directories WHERE directory_name = 'RESP_KEVIN';
