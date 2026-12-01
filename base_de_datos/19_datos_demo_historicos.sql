-- =====================================================================
-- Comercial Kevin - Sistema de Ventas
-- 19_datos_demo_historicos.sql     (OPCIONAL: SOLO PARA DEMOSTRACION)
--
-- Conexion: usuario KEVIN. Ejecutar con F5 DESPUES de 18_reportes_instalar.sql.
--
-- Carga datos ficticios de 5 anos para que los 35 reportes tengan que mostrar:
--   * 7 categorias y 40 productos (D001 a D040)       * 60 clientes
--   * 5 vendedores historicos (usuarios hist_*; NO pueden iniciar sesion,
--     su clave es aleatoria y desconocida)
--   * ~12 mil ventas con detalle, pago y comprobante (series B000 / F000),
--     cajas cerradas con algunas diferencias, anulaciones, ventas grandes
--   * movimientos de stock, accesos al sistema y registros de control
--
-- NO modifica tus datos reales ni el stock de tus productos reales.
-- Tarda entre 1 y 3 minutos. Para borrarlo todo: 19b_borrar_datos_demo.sql
-- Si ves caracteres raros en las tildes: Tools > Preferences > Environment >
-- Encoding = UTF-8 y vuelve a abrir el archivo.
-- =====================================================================

SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE

DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'CTRL_ANULACION';
  IF v_n = 0 THEN
    raise_application_error(-20930, 'Primero ejecute 18_reportes_instalar.sql.');
  END IF;
  SELECT COUNT(*) INTO v_n FROM empleado WHERE usuario = 'hist_rosa';
  IF v_n > 0 THEN
    raise_application_error(-20931, 'Los datos demo ya estan cargados. Para repetirlos, ejecute antes 19b_borrar_datos_demo.sql.');
  END IF;
  SELECT COUNT(*) INTO v_n FROM empleado WHERE rol = 'ADMIN' AND estado = 'A';
  IF v_n = 0 THEN
    raise_application_error(-20932, 'No hay un administrador activo: ejecute primero 01_instalar_sistema.sql.');
  END IF;
END;
/

DECLARE
  TYPE t_num IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  TYPE t_str IS TABLE OF VARCHAR2(200) INDEX BY PLS_INTEGER;
  TYPE t_nom IS VARRAY(12) OF VARCHAR2(30);

  v_nom t_nom := t_nom('Juan','María','Carlos','Rosa','Luis','Carmen','José','Ana','Pedro','Lucía','Miguel','Elena');
  v_ape t_nom := t_nom('Quispe','Rojas','Flores','Huamán','Torres','Salazar','Mendoza','Chávez','Ramos','Vargas','Castillo','Ríos');

  v_admin   NUMBER;
  v_usr_adm VARCHAR2(30);
  v_pv      NUMBER;
  v_tmp     NUMBER;

  -- productos que se venden
  v_pid  t_num;  v_pprecio t_num;  v_pmin t_num;  v_punidad t_str;  v_np PLS_INTEGER := 0;
  -- clientes
  v_cid  t_num;  v_cruc t_num;  v_nc PLS_INTEGER := 0;
  -- vendedores historicos (1..5) y su peso de ventas por ano (indice = ano*10 + vendedor)
  v_vid  t_num;  v_vusr t_str;  v_peso t_num;

  v_hoy   DATE := pkg_rep_util.hoy;
  v_start DATE;
  v_end   DATE;
  v_ano0  NUMBER;

  -- acumuladores de caja del dia (por vendedor)
  v_cj t_num;  v_ef t_num;  v_ta t_num;  v_yp t_num;  v_tr t_num;  v_nv t_num;

  -- datos de la venta que se esta armando
  v_it_p t_num;  v_it_q t_num;  v_it_pre t_num;  v_it_sub t_num;

  d        DATE;
  yi       PLS_INTEGER;
  v_dow    VARCHAR2(3);
  v_nd     PLS_INTEGER;
  v_wsum   NUMBER;
  v_r      NUMBER;
  v_acum   NUMBER;
  v_vi     PLS_INTEGER;
  v_ci     PLS_INTEGER;
  v_k      PLS_INTEGER;
  v_nit    PLS_INTEGER;
  v_idx    PLS_INTEGER;
  v_dup    BOOLEAN;
  v_q      NUMBER;
  v_pre    NUMBER;
  v_factor NUMBER;
  v_total  NUMBER;
  v_subt   NUMBER;
  v_igv    NUMBER;
  v_ts     DATE;
  v_ts_a   DATE;
  v_min    NUMBER;
  v_anula  BOOLEAN;
  v_motivo VARCHAR2(200);
  v_idv    NUMBER;
  v_medio  VARCHAR2(15);
  v_recib  NUMBER;
  v_vuelto NUMBER;
  v_tipo   VARCHAR2(10);
  v_serie  VARCHAR2(4);
  v_num    NUMBER;
  v_nb     NUMBER := 0;
  v_nf     NUMBER := 0;
  v_nventas NUMBER := 0;
  v_esp    NUMBER;
  v_dif    NUMBER;
  v_caja   NUMBER;
  v_c_ef NUMBER; v_c_ta NUMBER; v_c_yp NUMBER; v_c_tr NUMBER; v_c_nv NUMBER;
  v_fecha  DATE;
  v_ant    NUMBER;
  v_nue    NUMBER;

  PROCEDURE add_cat (p_nombre IN VARCHAR2) IS
  BEGIN
    INSERT INTO categoria (nombre)
    SELECT p_nombre FROM dual WHERE NOT EXISTS (SELECT 1 FROM categoria WHERE nombre = p_nombre);
  END add_cat;

  PROCEDURE add_prod (p_cod IN VARCHAR2, p_nombre IN VARCHAR2, p_cat IN VARCHAR2, p_und IN VARCHAR2,
                      p_precio IN NUMBER, p_stock IN NUMBER, p_min IN NUMBER, p_vende IN NUMBER) IS
    v_cat NUMBER;
    v_id  NUMBER;
  BEGIN
    SELECT id_categoria INTO v_cat FROM categoria WHERE nombre = p_cat;
    INSERT INTO producto (codigo, nombre, id_categoria, unidad_medida, precio_venta, stock_actual, stock_minimo)
    VALUES (p_cod, p_nombre, v_cat, p_und, p_precio, p_stock, p_min)
    RETURNING id_producto INTO v_id;
    IF p_vende = 1 THEN
      v_np := v_np + 1;
      v_pid(v_np)     := v_id;
      v_pprecio(v_np) := p_precio;
      v_pmin(v_np)    := p_min;
      v_punidad(v_np) := p_und;
    END IF;
  END add_prod;

  PROCEDURE add_emp (p_vi IN PLS_INTEGER, p_usr IN VARCHAR2, p_nom IN VARCHAR2, p_ape IN VARCHAR2,
                     p_dni IN VARCHAR2, p_estado IN VARCHAR2) IS
    v_id NUMBER;
  BEGIN
    INSERT INTO empleado (dni, nombres, apellidos, telefono, usuario, clave_hash, rol, estado)
    VALUES (p_dni, p_nom, p_ape, '9' || LPAD(TRUNC(DBMS_RANDOM.VALUE(0, 99999999)), 8, '0'), p_usr,
            RAWTOHEX(STANDARD_HASH(DBMS_RANDOM.STRING('X', 24), 'SHA256')), 'VENDEDOR', p_estado)
    RETURNING id_empleado INTO v_id;
    v_vid(p_vi)  := v_id;
    v_vusr(p_vi) := p_usr;
  END add_emp;

  PROCEDURE pesos (p_vi IN PLS_INTEGER, p0 IN NUMBER, p1 IN NUMBER, p2 IN NUMBER, p3 IN NUMBER, p4 IN NUMBER) IS
  BEGIN
    v_peso(0 * 10 + p_vi) := p0;
    v_peso(1 * 10 + p_vi) := p1;
    v_peso(2 * 10 + p_vi) := p2;
    v_peso(3 * 10 + p_vi) := p3;
    v_peso(4 * 10 + p_vi) := p4;
  END pesos;

BEGIN
  DBMS_RANDOM.SEED(2026);
  v_start := ADD_MONTHS(TRUNC(v_hoy, 'YYYY'), -48);   -- 1 de enero de hace 4 anos
  v_end   := v_hoy - 1;                                -- hasta ayer
  v_ano0  := EXTRACT(YEAR FROM v_start);

  SELECT MIN(id_empleado) INTO v_admin FROM empleado WHERE rol = 'ADMIN' AND estado = 'A';
  SELECT usuario INTO v_usr_adm FROM empleado WHERE id_empleado = v_admin;
  SELECT MIN(id_punto_venta) INTO v_pv FROM punto_venta WHERE estado = 'A';
  IF v_pv IS NULL THEN
    SELECT MIN(id_punto_venta) INTO v_pv FROM punto_venta;
  END IF;
  pkg_auditoria_int.fijar_actor(v_admin);

  -- ------------------------------------------------------------ categorias
  add_cat('Abarrotes');  add_cat('Bebidas');  add_cat('Limpieza');  add_cat('Ferretería');
  add_cat('Librería');   add_cat('Snacks y dulces');  add_cat('Cuidado personal');

  -- ------------------------------------------------------------ productos
  --        codigo   nombre                         categoria          und    precio stock min vende
  add_prod('D001','Arroz superior 5 kg',            'Abarrotes',       'UND', 22.50,  40, 10, 1);
  add_prod('D002','Fideos spaghetti 500 g',         'Abarrotes',       'UND',  3.80,  80, 20, 1);
  add_prod('D003','Azúcar blanca 1 kg',             'Abarrotes',       'UND',  4.60,  60, 15, 1);
  add_prod('D004','Aceite vegetal 1 L',             'Abarrotes',       'UND', 10.90,  45, 12, 1);
  add_prod('D005','Leche evaporada 400 g',          'Abarrotes',       'UND',  4.50,  90, 24, 1);
  add_prod('D006','Atún en aceite 170 g',           'Abarrotes',       'UND',  6.50,   4, 10, 1);
  add_prod('D007','Harina preparada 1 kg',          'Abarrotes',       'UND',  5.20,  30,  8, 1);
  add_prod('D008','Sal de mesa 1 kg',               'Abarrotes',       'UND',  2.00,  50, 10, 1);
  add_prod('D009','Lentejas a granel',              'Abarrotes',       'KG',   8.50,  25,  6, 1);
  add_prod('D010','Frijol canario a granel',        'Abarrotes',       'KG',   9.80,  20,  6, 1);
  add_prod('D011','Gaseosa 2 L',                    'Bebidas',         'UND',  9.50,  48, 12, 1);
  add_prod('D012','Agua mineral 625 ml',            'Bebidas',         'UND',  2.20, 120, 30, 1);
  add_prod('D013','Jugo de naranja 1 L',            'Bebidas',         'UND',  6.80,  30,  8, 1);
  add_prod('D014','Cerveza en lata 355 ml',         'Bebidas',         'UND',  4.90,   0, 12, 1);
  add_prod('D015','Bebida energizante 473 ml',      'Bebidas',         'UND',  5.50,  24,  6, 1);
  add_prod('D016','Té helado 500 ml',               'Bebidas',         'UND',  3.50,  36,  8, 1);
  add_prod('D017','Detergente en polvo 2 kg',       'Limpieza',        'UND', 21.90,  20,  5, 1);
  add_prod('D018','Lejía 1 L',                      'Limpieza',        'UND',  5.40,  35,  8, 1);
  add_prod('D019','Lavavajilla 750 ml',             'Limpieza',        'UND',  8.90,  28,  6, 1);
  add_prod('D020','Papel higiénico x4',             'Limpieza',        'UND',  7.90,   6,  8, 1);
  add_prod('D021','Desinfectante 900 ml',           'Limpieza',        'UND',  9.70,  22,  6, 1);
  add_prod('D022','Escoba',                         'Limpieza',        'UND', 14.00,  12,  3, 1);
  add_prod('D023','Martillo 14 oz',                 'Ferretería',      'UND', 25.00,  10,  3, 1);
  add_prod('D024','Destornillador plano',           'Ferretería',      'UND',  6.50,  18,  4, 1);
  add_prod('D025','Cinta aislante',                 'Ferretería',      'UND',  4.00,  40, 10, 1);
  add_prod('D026','Clavos de 3 pulgadas a granel',  'Ferretería',      'KG',   9.50,  15,  3, 1);
  add_prod('D027','Foco LED 9 W',                   'Ferretería',      'UND',  6.90,   2,  5, 1);
  add_prod('D028','Candado de 40 mm',               'Ferretería',      'UND', 18.00,   9,  3, 1);
  add_prod('D029','Cuaderno cuadriculado A4',       'Librería',        'UND',  5.80,  60, 12, 1);
  add_prod('D030','Caja de lápices HB',             'Librería',        'UND',  9.50,  25,  6, 1);
  add_prod('D031','Borrador blanco',                'Librería',        'UND',  1.00, 100, 20, 1);
  add_prod('D032','Papel bond A4 x100',             'Librería',        'UND', 12.50,  30,  8, 1);
  add_prod('D033','Marcadores x4',                  'Librería',        'UND', 11.00,  20,  5, 1);
  add_prod('D034','Galletas de soda x6',            'Snacks y dulces', 'UND',  5.30,  70, 15, 1);
  add_prod('D035','Chocolate en barra 40 g',        'Snacks y dulces', 'UND',  2.50, 110, 25, 1);
  add_prod('D036','Papas fritas 120 g',             'Snacks y dulces', 'UND',  4.20,  45, 10, 1);
  add_prod('D037','Caramelos a granel',             'Snacks y dulces', 'KG',  14.00,  10,  3, 1);
  -- Estos 3 NO se venden nunca (sirven para el reporte de productos sin rotacion)
  add_prod('D038','Shampoo 400 ml',                 'Cuidado personal','UND', 14.90,  35,  6, 0);
  add_prod('D039','Jabón de tocador x3',            'Cuidado personal','UND',  7.20,  40,  8, 0);
  add_prod('D040','Pasta dental 100 ml',            'Cuidado personal','UND',  6.30,  50, 10, 0);

  -- ------------------------------------------------------------ clientes (45 DNI y 15 RUC)
  FOR n IN 1 .. 60 LOOP
    DECLARE
      v_id  NUMBER;
      v_tp  VARCHAR2(3);
      v_doc VARCHAR2(12);
      v_rz  VARCHAR2(150);
    BEGIN
      IF n <= 45 THEN
        v_tp  := 'DNI';
        v_doc := '39' || LPAD(n, 6, '0');
        v_rz  := v_nom(TRUNC(DBMS_RANDOM.VALUE(1, 13))) || ' ' || v_ape(TRUNC(DBMS_RANDOM.VALUE(1, 13)))
                 || ' ' || v_ape(TRUNC(DBMS_RANDOM.VALUE(1, 13)));
      ELSE
        v_tp  := 'RUC';
        v_doc := '2099' || LPAD(n, 7, '0');
        v_rz  := CASE MOD(n, 3) WHEN 0 THEN 'Bodega ' WHEN 1 THEN 'Comercial ' ELSE 'Distribuidora ' END
                 || v_ape(TRUNC(DBMS_RANDOM.VALUE(1, 13))) || ' S.A.C.';
      END IF;
      INSERT INTO cliente (tipo_documento, numero_documento, nombre_razon_social, telefono, direccion)
      VALUES (v_tp, v_doc, v_rz, '9' || LPAD(TRUNC(DBMS_RANDOM.VALUE(0, 99999999)), 8, '0'),
              'Av. Los Olivos ' || (100 + n) || ', Lima')
      RETURNING id_cliente INTO v_id;
      v_nc := v_nc + 1;
      v_cid(v_nc)  := v_id;
      v_cruc(v_nc) := CASE WHEN v_tp = 'RUC' THEN 1 ELSE 0 END;
    END;
  END LOOP;

  -- ------------------------------------------------------------ vendedores historicos
  add_emp(1, 'hist_rosa',  'Rosa',  'Mendoza Paredes', '71000001', 'A');
  add_emp(2, 'hist_luis',  'Luis',  'Vargas Ríos',     '71000002', 'A');
  add_emp(3, 'hist_carla', 'Carla', 'Salazar Torres',  '71000003', 'A');
  add_emp(4, 'hist_pedro', 'Pedro', 'Castillo Ramos',  '71000004', 'I');
  add_emp(5, 'hist_ana',   'Ana',   'Chávez Flores',   '71000005', 'A');
  --          ano:  -4   -3   -2   -1   actual
  pesos(1, 1.0, 1.2, 1.4, 1.7, 2.0);   -- Rosa: crece todos los anos
  pesos(2, 2.0, 2.2, 1.8, 1.4, 1.0);   -- Luis: fuerte al inicio, luego baja
  pesos(3, 0.0, 0.0, 1.0, 1.5, 1.9);   -- Carla: entra hace 2 anos
  pesos(4, 1.2, 1.4, 1.0, 0.0, 0.0);   -- Pedro: se fue hace 2 anos
  pesos(5, 0.0, 0.0, 0.0, 0.8, 1.6);   -- Ana: entra el ano pasado
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Productos, clientes y vendedores cargados. Generando ventas...');

  -- ------------------------------------------------------------ ventas dia por dia
  d := v_start;
  WHILE d <= v_end LOOP
    yi    := EXTRACT(YEAR FROM d) - v_ano0;                       -- 0 (mas antiguo) .. 4 (actual)
    v_dow := TO_CHAR(d, 'DY', 'NLS_DATE_LANGUAGE=ENGLISH');
    v_nd  := ROUND((4 + yi) * CASE WHEN v_dow IN ('SAT', 'SUN') THEN 1.4 ELSE 1 END
                   * (0.7 + 0.6 * DBMS_RANDOM.VALUE));
    v_wsum := 0;
    FOR vi IN 1 .. 5 LOOP
      v_wsum := v_wsum + v_peso(yi * 10 + vi);
    END LOOP;
    v_factor := 1 / POWER(1.04, 4 - yi);                          -- los precios antiguos eran menores

    FOR s IN 1 .. v_nd LOOP
      -- vendedor (segun su peso en ese ano)
      v_r := DBMS_RANDOM.VALUE * v_wsum;
      v_acum := 0;
      v_vi := 1;
      FOR vi IN 1 .. 5 LOOP
        v_acum := v_acum + v_peso(yi * 10 + vi);
        IF v_r <= v_acum AND v_peso(yi * 10 + vi) > 0 THEN
          v_vi := vi;
          EXIT;
        END IF;
      END LOOP;

      -- caja del vendedor en ese dia (se crea al primer movimiento)
      IF NOT v_cj.EXISTS(v_vi) THEN
        INSERT INTO caja (id_empleado, id_punto_venta, fecha_apertura, monto_inicial, fecha_cierre,
                          efectivo_contado, estado)
        VALUES (v_vid(v_vi), v_pv, d + 7.5 / 24, 100, d + 22 / 24, 0, 'CERRADA')
        RETURNING id_caja INTO v_tmp;
        v_cj(v_vi) := v_tmp;
        v_ef(v_vi) := 0;  v_ta(v_vi) := 0;  v_yp(v_vi) := 0;  v_tr(v_vi) := 0;  v_nv(v_vi) := 0;
      END IF;

      -- cliente
      v_ci := TRUNC(DBMS_RANDOM.VALUE(1, v_nc + 1));

      -- items (1 a 4 productos distintos; los primeros del catalogo se venden mas)
      v_k := 1 + TRUNC(DBMS_RANDOM.VALUE(0, 4));
      v_nit := 0;
      v_total := 0;
      FOR j IN 1 .. v_k LOOP
        v_idx := 1 + TRUNC(v_np * POWER(DBMS_RANDOM.VALUE, 2));
        v_dup := FALSE;
        FOR z IN 1 .. v_nit LOOP
          IF v_it_p(z) = v_pid(v_idx) THEN
            v_dup := TRUE;
          END IF;
        END LOOP;
        IF NOT v_dup THEN
          v_nit := v_nit + 1;
          v_it_p(v_nit) := v_pid(v_idx);
          IF v_punidad(v_idx) = 'KG' THEN
            v_q := ROUND(DBMS_RANDOM.VALUE(0.25, 3), 2);
          ELSE
            v_q := 1 + TRUNC(POWER(DBMS_RANDOM.VALUE, 2) * 4);
          END IF;
          IF v_cruc(v_ci) = 1 AND DBMS_RANDOM.VALUE < 0.35 THEN
            v_q := v_q * (2 + TRUNC(DBMS_RANDOM.VALUE(0, 8)));    -- compras grandes de empresas
          END IF;
          v_pre := ROUND(v_pprecio(v_idx) * v_factor, 2);
          v_it_q(v_nit)   := v_q;
          v_it_pre(v_nit) := v_pre;
          v_it_sub(v_nit) := ROUND(v_q * v_pre, 2);
          v_total := v_total + v_it_sub(v_nit);
        END IF;
      END LOOP;
      v_subt := ROUND(v_total / 1.18, 2);
      v_igv  := v_total - v_subt;

      -- fecha, estado y anulacion (2% de las ventas)
      v_ts    := d + (8 + DBMS_RANDOM.VALUE * 13.9) / 24;
      v_anula := DBMS_RANDOM.VALUE < 0.02;
      v_min   := 1 + TRUNC(DBMS_RANDOM.VALUE(0, 40));
      v_ts_a  := v_ts + v_min / 1440;
      v_motivo := CASE TRUNC(DBMS_RANDOM.VALUE(0, 4))
                    WHEN 0 THEN 'Error en el producto registrado'
                    WHEN 1 THEN 'El cliente desistió de la compra'
                    WHEN 2 THEN 'Error en la cantidad'
                    ELSE 'Medio de pago incorrecto' END;

      IF v_anula THEN
        INSERT INTO venta (fecha_venta, id_cliente, id_empleado, subtotal, igv, total, estado,
                           fecha_anulacion, id_empleado_anula, motivo_anulacion, id_caja)
        VALUES (v_ts, v_cid(v_ci), v_vid(v_vi), v_subt, v_igv, v_total, 'ANULADA',
                v_ts_a, v_admin, v_motivo, v_cj(v_vi))
        RETURNING id_venta INTO v_idv;
        INSERT INTO ctrl_anulacion (fecha, id_venta, total, id_vendedor, id_anula, motivo, minutos)
        VALUES (v_ts_a, v_idv, v_total, v_vid(v_vi), v_admin, v_motivo, v_min);
      ELSE
        INSERT INTO venta (fecha_venta, id_cliente, id_empleado, subtotal, igv, total, estado, id_caja)
        VALUES (v_ts, v_cid(v_ci), v_vid(v_vi), v_subt, v_igv, v_total, 'EMITIDA', v_cj(v_vi))
        RETURNING id_venta INTO v_idv;
        IF v_total >= pkg_rep_util.umbral_venta THEN
          INSERT INTO ctrl_venta_atipica (fecha, id_venta, id_empleado, id_cliente, total, umbral)
          VALUES (v_ts, v_idv, v_vid(v_vi), v_cid(v_ci), v_total, pkg_rep_util.umbral_venta);
        END IF;
      END IF;
      v_nventas := v_nventas + 1;

      FOR j IN 1 .. v_nit LOOP
        INSERT INTO detalle_venta (id_venta, id_producto, cantidad, precio_unitario, subtotal)
        VALUES (v_idv, v_it_p(j), v_it_q(j), v_it_pre(j), v_it_sub(j));
      END LOOP;

      -- pago
      v_r := DBMS_RANDOM.VALUE;
      v_medio := CASE WHEN v_r < 0.55 THEN 'EFECTIVO'
                      WHEN v_r < 0.80 THEN 'YAPE_PLIN'
                      WHEN v_r < 0.95 THEN 'TARJETA'
                      ELSE 'TRANSFERENCIA' END;
      IF v_medio = 'EFECTIVO' THEN
        v_recib  := CEIL(v_total / 10) * 10;
      ELSE
        v_recib  := v_total;
      END IF;
      v_vuelto := v_recib - v_total;
      INSERT INTO pago (id_venta, medio_pago, monto_recibido, vuelto, fecha_pago, estado)
      VALUES (v_idv, v_medio, v_recib, v_vuelto, v_ts,
              CASE WHEN v_anula THEN 'ANULADO' ELSE 'REGISTRADO' END);

      -- comprobante (boleta; factura si el cliente tiene RUC)
      IF v_cruc(v_ci) = 1 THEN
        v_nf := v_nf + 1;  v_tipo := 'FACTURA';  v_serie := 'F000';  v_num := v_nf;
      ELSE
        v_nb := v_nb + 1;  v_tipo := 'BOLETA';   v_serie := 'B000';  v_num := v_nb;
      END IF;
      INSERT INTO comprobante (id_venta, tipo, serie, numero, fecha_emision, estado)
      VALUES (v_idv, v_tipo, v_serie, v_num, v_ts, CASE WHEN v_anula THEN 'ANULADO' ELSE 'EMITIDO' END);

      -- totales de la caja (solo ventas vigentes)
      IF NOT v_anula THEN
        v_nv(v_vi) := v_nv(v_vi) + 1;
        IF v_medio = 'EFECTIVO' THEN
          v_ef(v_vi) := v_ef(v_vi) + v_total;
        ELSIF v_medio = 'TARJETA' THEN
          v_ta(v_vi) := v_ta(v_vi) + v_total;
        ELSIF v_medio = 'YAPE_PLIN' THEN
          v_yp(v_vi) := v_yp(v_vi) + v_total;
        ELSE
          v_tr(v_vi) := v_tr(v_vi) + v_total;
        END IF;
      END IF;
    END LOOP;   -- ventas del dia

    -- cierre de las cajas del dia (con alguna diferencia al contar)
    v_vi := v_cj.FIRST;
    WHILE v_vi IS NOT NULL LOOP
      v_caja := v_cj(v_vi);
      v_c_ef := v_ef(v_vi);  v_c_ta := v_ta(v_vi);  v_c_yp := v_yp(v_vi);
      v_c_tr := v_tr(v_vi);  v_c_nv := v_nv(v_vi);
      v_esp  := 100 + v_c_ef;
      v_dif  := 0;
      IF DBMS_RANDOM.VALUE < CASE WHEN v_vi = 2 THEN 0.16 ELSE 0.07 END THEN
        v_dif := ROUND(DBMS_RANDOM.VALUE(1, 30), 2);
        IF DBMS_RANDOM.VALUE < 0.65 THEN
          v_dif := -v_dif;
        END IF;
      END IF;
      UPDATE caja
         SET num_ventas          = v_c_nv,
             total_efectivo      = v_c_ef,
             total_tarjeta       = v_c_ta,
             total_yape_plin     = v_c_yp,
             total_transferencia = v_c_tr,
             efectivo_esperado   = v_esp,
             efectivo_contado    = v_esp + v_dif,
             diferencia          = v_dif,
             observacion         = CASE WHEN v_dif <> 0 THEN 'Diferencia al contar (datos demo)' END
       WHERE id_caja = v_caja;
      IF v_dif <> 0 THEN
        INSERT INTO ctrl_caja_diferencia (fecha, id_caja, id_empleado, id_punto_venta, esperado, contado,
                                          diferencia, observacion)
        VALUES (d + 22 / 24, v_caja, v_vid(v_vi), v_pv, v_esp, v_esp + v_dif, v_dif,
                'Diferencia al contar (datos demo)');
      END IF;
      v_vi := v_cj.NEXT(v_vi);
    END LOOP;
    v_cj.DELETE;  v_ef.DELETE;  v_ta.DELETE;  v_yp.DELETE;  v_tr.DELETE;  v_nv.DELETE;

    IF TO_CHAR(d, 'MMDD') = '1231' THEN
      COMMIT;
      DBMS_OUTPUT.PUT_LINE('Ano ' || EXTRACT(YEAR FROM d) || ' listo. Ventas acumuladas: ' || v_nventas);
    END IF;
    d := d + 1;
  END LOOP;
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Ventas generadas: ' || v_nventas);

  -- ------------------------------------------------------------ movimientos de stock (consistentes entre si)
  -- Cada mes entra mercaderia por 115% de lo que se vende ese mes; cada venta descuenta su cantidad.
  INSERT INTO movimiento_stock (id_producto, fecha_mov, tipo, cantidad, stock_resultante, id_venta, id_empleado, observacion)
  SELECT m.id_producto, m.fecha_mov, m.tipo, m.cantidad,
         SUM(m.cantidad) OVER (PARTITION BY m.id_producto ORDER BY m.fecha_mov, m.orden, NVL(m.id_venta, 0)
                               ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW),
         m.id_venta, m.id_empleado, m.obs
    FROM (
      SELECT d.id_producto, v.fecha_venta AS fecha_mov, 'SALIDA_VENTA' AS tipo, -d.cantidad AS cantidad,
             1 AS orden, v.id_venta, v.id_empleado, 'Venta (demo histórico)' AS obs
        FROM detalle_venta d
        JOIN venta v    ON v.id_venta = d.id_venta
        JOIN producto p ON p.id_producto = d.id_producto
       WHERE v.estado = 'EMITIDA' AND p.codigo LIKE 'D0%'
      UNION ALL
      SELECT x.id_producto, CAST(x.mes + 7 / 24 AS TIMESTAMP), 'INGRESO', CEIL(x.unidades * 1.15),
             0, NULL, v_admin, 'Reposición mensual (demo histórico)'
        FROM (SELECT d2.id_producto, TRUNC(v2.fecha_venta, 'MM') AS mes, SUM(d2.cantidad) AS unidades
                FROM detalle_venta d2
                JOIN venta v2    ON v2.id_venta = d2.id_venta
                JOIN producto p2 ON p2.id_producto = d2.id_producto
               WHERE v2.estado = 'EMITIDA' AND p2.codigo LIKE 'D0%'
               GROUP BY d2.id_producto, TRUNC(v2.fecha_venta, 'MM')) x
    ) m;
  DBMS_OUTPUT.PUT_LINE('Movimientos de stock: ' || SQL%ROWCOUNT);

  -- ------------------------------------------------------------ accesos al sistema (ultimos 400 dias)
  FOR k IN 0 .. 399 LOOP
    d  := v_hoy - 1 - k;
    yi := EXTRACT(YEAR FROM d) - v_ano0;
    FOR vi IN 1 .. 5 LOOP
      IF v_peso(yi * 10 + vi) > 0 THEN
        IF DBMS_RANDOM.VALUE < 0.05 THEN
          INSERT INTO acceso_log (fecha, usuario, id_empleado, resultado, origen)
          VALUES (d + (7.4 + DBMS_RANDOM.VALUE * 0.1) / 24, v_vusr(vi), v_vid(vi), 'CLAVE_INCORRECTA', 'demo');
        END IF;
        INSERT INTO acceso_log (fecha, usuario, id_empleado, resultado, origen)
        VALUES (d + (7.5 + DBMS_RANDOM.VALUE * 0.5) / 24, v_vusr(vi), v_vid(vi), 'EXITO', 'demo');
      END IF;
    END LOOP;
    INSERT INTO acceso_log (fecha, usuario, id_empleado, resultado, origen)
    VALUES (d + (7 + DBMS_RANDOM.VALUE) / 24, v_usr_adm, v_admin, 'EXITO', 'demo');
    IF DBMS_RANDOM.VALUE < 0.02 THEN
      INSERT INTO acceso_log (fecha, usuario, id_empleado, resultado, origen)
      VALUES (d + 12 / 24, 'cajero', NULL, 'USUARIO_INEXISTENTE', 'demo');
    END IF;
  END LOOP;
  -- un intento de adivinar la clave de un vendedor, hace 40 dias
  FOR i IN 1 .. 5 LOOP
    INSERT INTO acceso_log (fecha, usuario, id_empleado, resultado, origen)
    VALUES (v_hoy - 40 + (22 + i / 60) / 24, v_vusr(1), v_vid(1), 'CLAVE_INCORRECTA', 'demo');
  END LOOP;
  INSERT INTO acceso_log (fecha, usuario, id_empleado, resultado, origen)
  VALUES (v_hoy - 40 + 22.1 / 24, v_vusr(1), v_vid(1), 'BLOQUEO_APLICADO', 'demo');

  -- ------------------------------------------------------------ registros de control (precios y stock critico)
  FOR i IN 1 .. LEAST(v_np, 24) LOOP
    FOR k IN 1 .. 3 LOOP
      v_fecha := v_start + TRUNC(DBMS_RANDOM.VALUE(0, v_end - v_start)) + 9 / 24;
      v_ant := ROUND(v_pprecio(i) * DBMS_RANDOM.VALUE(0.8, 1.1), 2);
      v_nue := ROUND(v_ant * (1 + DBMS_RANDOM.VALUE(-0.08, 0.32)), 2);
      IF v_nue <> v_ant AND v_nue > 0 AND v_ant > 0 THEN
        INSERT INTO ctrl_cambio_precio (fecha, id_producto, precio_anterior, precio_nuevo, usuario_bd)
        VALUES (v_fecha, v_pid(i), v_ant, v_nue, 'KEVIN_APP');
        INSERT INTO auditoria (fecha, id_empleado, usuario_bd, origen, tabla, id_registro, accion, campo,
                               valor_anterior, valor_nuevo)
        VALUES (v_fecha, v_admin, 'KEVIN_APP', 'demo', 'PRODUCTO', v_pid(i), 'UPDATE', 'precio_venta',
                TO_CHAR(v_ant, 'FM999999990.00'), TO_CHAR(v_nue, 'FM999999990.00'));
      END IF;
    END LOOP;
  END LOOP;

  FOR i IN 1 .. 40 LOOP
    v_idx   := TRUNC(DBMS_RANDOM.VALUE(1, v_np + 1));
    v_fecha := v_end - TRUNC(DBMS_RANDOM.VALUE(0, 700)) + 15 / 24;
    INSERT INTO ctrl_stock_critico (fecha, id_producto, stock_anterior, stock_resultante, stock_minimo)
    VALUES (v_fecha, v_pid(v_idx), v_pmin(v_idx) + 1 + TRUNC(DBMS_RANDOM.VALUE(0, 4)),
            TRUNC(v_pmin(v_idx) * DBMS_RANDOM.VALUE(0, 1)), v_pmin(v_idx));
  END LOOP;
  COMMIT;

  DBMS_OUTPUT.PUT_LINE('Listo. Ejecuta 20_pruebas_reportes.sql para comprobar los 35 reportes.');
END;
/

-- VERIFICACION (cantidades aproximadas; las ventas varian un poco)
SELECT (SELECT COUNT(*) FROM producto WHERE codigo LIKE 'D0%')                           AS productos_demo,
       (SELECT COUNT(*) FROM empleado WHERE usuario LIKE 'hist\_%' ESCAPE '\')           AS vendedores_hist,
       (SELECT COUNT(*) FROM venta v JOIN empleado e ON e.id_empleado = v.id_empleado
         WHERE e.usuario LIKE 'hist\_%' ESCAPE '\')                                      AS ventas_demo,
       (SELECT COUNT(*) FROM ctrl_anulacion)                                             AS anulaciones,
       (SELECT COUNT(*) FROM ctrl_venta_atipica)                                         AS ventas_grandes,
       (SELECT COUNT(*) FROM ctrl_caja_diferencia)                                       AS cajas_con_diferencia
  FROM dual;
