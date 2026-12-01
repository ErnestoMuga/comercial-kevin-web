-- =====================================================================
-- PRUEBA DE RESTAURACION (un respaldo que nunca se probo no es un respaldo)
-- Restaura el .dmp en un esquema APARTE (KEVIN_PRUEBA) sin tocar el real.
-- 1) Como SYSTEM en XEPDB1:  ejecutar este bloque.
-- 2) En CMD:
--    impdp KEVIN/CLAVE@localhost:1521/XEPDB1 directory=RESP_KEVIN dumpfile=kevin_AAAAMMDD_HHMM.dmp ^
--          remap_schema=KEVIN:KEVIN_PRUEBA logfile=restaurar_prueba.log
-- 3) Verificar:  SELECT COUNT(*) FROM kevin_prueba.venta;  (debe coincidir con kevin.venta)
-- 4) Limpiar:    DROP USER kevin_prueba CASCADE;
-- =====================================================================
CREATE USER kevin_prueba IDENTIFIED BY "Prueba_2026" QUOTA UNLIMITED ON users;
GRANT CREATE SESSION, CREATE TABLE, CREATE SEQUENCE, CREATE PROCEDURE, CREATE TRIGGER, CREATE VIEW TO kevin_prueba;
