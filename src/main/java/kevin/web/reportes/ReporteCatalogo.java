package kevin.web.reportes;

import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * Catalogo de los 35 reportes. Cada uno corresponde a un procedimiento de Oracle
 * (paquetes PKG_REP_BASICOS, PKG_REP_ESPECIFICOS, PKG_REP_COMPLEJOS y PKG_REP_CONTROL).
 */
public final class ReporteCatalogo {

    public static final List<ReporteDef> TODOS = List.of(
        new ReporteDef("B01", CategoriaReporte.BASICO, "Catálogo de productos activos",
                "Código, nombre, unidad, precio con y sin IGV y stock de cada producto activo. Usa la tabla PRODUCTO con UPPER y ROUND.",
                "pkg_rep_basicos.b01", false, false),
        new ReporteDef("B02", CategoriaReporte.BASICO, "Productos con stock bajo o agotado",
                "Productos cuyo stock actual es igual o menor al mínimo, con el faltante y su situación. Tabla PRODUCTO.",
                "pkg_rep_basicos.b02", false, false),
        new ReporteDef("B03", CategoriaReporte.BASICO, "Resumen de inventario por unidad de medida",
                "Cantidad de productos, stock, precios (promedio, mínimo y máximo) y valor del inventario por UND y KG. Funciones de grupo sobre PRODUCTO.",
                "pkg_rep_basicos.b03", false, false),
        new ReporteDef("B04", CategoriaReporte.BASICO, "Directorio de clientes activos",
                "Tipo y número de documento, nombre, teléfono y dirección de los clientes activos. Tabla CLIENTE con INITCAP y NVL.",
                "pkg_rep_basicos.b04", false, false),
        new ReporteDef("B05", CategoriaReporte.BASICO, "Clientes por tipo de documento",
                "Cuántos clientes hay con DNI, RUC y CE, cuántos están activos y su porcentaje. Tabla CLIENTE con función analítica.",
                "pkg_rep_basicos.b05", false, false),
        new ReporteDef("B06", CategoriaReporte.BASICO, "Personal del sistema",
                "Usuarios, nombres, DNI, rol y estado de los empleados. Tabla EMPLEADO.",
                "pkg_rep_basicos.b06", false, true),
        new ReporteDef("B07", CategoriaReporte.BASICO, "Ventas por día",
                "Número de ventas, total, ticket promedio y venta mayor de cada día. Tabla VENTA.",
                "pkg_rep_basicos.b07", true, true),
        new ReporteDef("B08", CategoriaReporte.BASICO, "Ventas por mes con IGV",
                "Subtotal, IGV 18 % y total vendido en cada mes. Tabla VENTA.",
                "pkg_rep_basicos.b08", true, true),
        new ReporteDef("B09", CategoriaReporte.BASICO, "Medios de pago utilizados",
                "Cantidad, monto neto, promedio y porcentaje de cada medio de pago. Tabla PAGO.",
                "pkg_rep_basicos.b09", true, true),
        new ReporteDef("B10", CategoriaReporte.BASICO, "Accesos al sistema por resultado",
                "Intentos de inicio de sesión agrupados por resultado (éxito, clave incorrecta, bloqueo…). Tabla ACCESO_LOG.",
                "pkg_rep_basicos.b10", true, true),
        new ReporteDef("E01", CategoriaReporte.ESPECIFICO, "Vendedores que superaron sus propias ventas (últimos 5 años)",
                "Para cada vendedor y año compara su venta con el año anterior y con su mejor año previo, e indica si superó su récord. Ignora el rango de fechas: usa el año actual y los 4 anteriores.",
                "pkg_rep_especificos.e01", false, true),
        new ReporteDef("E02", CategoriaReporte.ESPECIFICO, "Ranking de vendedores",
                "Puesto, ventas, ticket promedio y participación de cada vendedor en el período.",
                "pkg_rep_especificos.e02", true, true),
        new ReporteDef("E03", CategoriaReporte.ESPECIFICO, "Los 20 productos más vendidos",
                "Ranking de productos por monto vendido, con categoría y unidades. Une detalle, venta, producto y categoría.",
                "pkg_rep_especificos.e03", true, true),
        new ReporteDef("E04", CategoriaReporte.ESPECIFICO, "Ventas por categoría",
                "Monto, unidades y porcentaje de las ventas de cada categoría de productos.",
                "pkg_rep_especificos.e04", true, true),
        new ReporteDef("E05", CategoriaReporte.ESPECIFICO, "Los 20 mejores clientes",
                "Clientes con mayor monto comprado, número de compras, ticket promedio y última compra.",
                "pkg_rep_especificos.e05", true, true),
        new ReporteDef("E06", CategoriaReporte.ESPECIFICO, "Ventas de cada vendedor por medio de pago",
                "Matriz vendedor × medio de pago (efectivo, tarjeta, Yape/Plin, transferencia).",
                "pkg_rep_especificos.e06", true, true),
        new ReporteDef("E07", CategoriaReporte.ESPECIFICO, "Comprobantes por tipo y serie",
                "Boletas y facturas emitidas, rango de numeración, anulados y monto vigente.",
                "pkg_rep_especificos.e07", true, true),
        new ReporteDef("E08", CategoriaReporte.ESPECIFICO, "Ventas anuladas",
                "Cada venta anulada con su comprobante, cliente, vendedor, quién la anuló y el motivo.",
                "pkg_rep_especificos.e08", true, true),
        new ReporteDef("E09", CategoriaReporte.ESPECIFICO, "Productos sin ventas en el período",
                "Productos activos que no se vendieron en el período, con su stock valorizado y su última venta.",
                "pkg_rep_especificos.e09", true, true),
        new ReporteDef("E10", CategoriaReporte.ESPECIFICO, "Cierres de caja por cajero y punto de venta",
                "Cajas del período con ventas, efectivo esperado, contado y diferencia.",
                "pkg_rep_especificos.e10", true, true),
        new ReporteDef("K01", CategoriaReporte.COMPLEJO, "Clasificación ABC de productos (Pareto)",
                "Programa PL/SQL con cursor explícito: acumula el porcentaje de ventas y clasifica cada producto en A, B o C.",
                "pkg_rep_complejos.k01", true, true),
        new ReporteDef("K02", CategoriaReporte.COMPLEJO, "Sugerencia de reposición de inventario",
                "Programa PL/SQL: calcula la venta diaria de 30 días, los días de cobertura y la cantidad sugerida a reponer, con prioridad. No usa fechas.",
                "pkg_rep_complejos.k02", false, true),
        new ReporteDef("K03", CategoriaReporte.COMPLEJO, "Flujo diario de ventas con acumulado y media móvil",
                "Programa PL/SQL con colección y WHILE: incluye los días sin ventas, el acumulado y la media móvil de 7 días (máximo 400 días).",
                "pkg_rep_complejos.k03", true, true),
        new ReporteDef("K04", CategoriaReporte.COMPLEJO, "Comisiones de vendedores por tramos",
                "Programa PL/SQL con registros y colecciones: calcula la comisión de cada vendedor con una escala referencial por tramos (1 %, 2 % y 3 %).",
                "pkg_rep_complejos.k04", true, true),
        new ReporteDef("K05", CategoriaReporte.COMPLEJO, "Cuadre de cajas con semáforo",
                "Programa PL/SQL con excepción propia: recalcula el efectivo esperado de cada caja cerrada, detecta inconsistencias y clasifica las diferencias.",
                "pkg_rep_complejos.k05", true, true),
        new ReporteDef("K06", CategoriaReporte.COMPLEJO, "Rotación de inventario por categoría",
                "Programa PL/SQL con SQL dinámico: unidades vendidas frente al stock actual y días de cobertura de cada categoría.",
                "pkg_rep_complejos.k06", true, true),
        new ReporteDef("K07", CategoriaReporte.COMPLEJO, "Segmentación de clientes (recencia, frecuencia, monto)",
                "Programa PL/SQL con BULK COLLECT y FORALL: clasifica a los clientes en campeón, activo, en riesgo o dormido. Por defecto mira los últimos 90 días.",
                "pkg_rep_complejos.k07", true, true),
        new ReporteDef("K08", CategoriaReporte.COMPLEJO, "Tendencia y proyección de ventas",
                "Programa PL/SQL con VARRAY: ventas de 12 meses, línea de tendencia por mínimos cuadrados y proyección de 3 meses. Usa solo el mes de «Hasta».",
                "pkg_rep_complejos.k08", true, true),
        new ReporteDef("K09", CategoriaReporte.COMPLEJO, "Kardex valorizado",
                "Programa PL/SQL con cursores anidados (uno con parámetro): movimientos de stock con saldo acumulado y su valor. Máximo 1,500 filas.",
                "pkg_rep_complejos.k09", true, true),
        new ReporteDef("K10", CategoriaReporte.COMPLEJO, "Conciliación de ventas",
                "Programa PL/SQL con funciones: verifica que cada venta coincida con su detalle, su pago y su comprobante, y lista las inconsistencias.",
                "pkg_rep_complejos.k10", true, true),
        new ReporteDef("C01", CategoriaReporte.CONTROL, "Control de cambios de precio",
                "Cambios de precio registrados por el trigger TRG_CTRL_PRECIO, con variación porcentual, nivel de alerta y quién lo hizo.",
                "pkg_rep_control.c01", true, true),
        new ReporteDef("C02", CategoriaReporte.CONTROL, "Control de anulaciones por vendedor",
                "Anulaciones registradas por el trigger TRG_CTRL_ANULACION: monto, porcentaje sobre sus ventas, tiempo hasta anular y semáforo.",
                "pkg_rep_control.c02", true, true),
        new ReporteDef("C03", CategoriaReporte.CONTROL, "Control de stock crítico",
                "Veces que cada producto cayó bajo su stock mínimo (trigger TRG_CTRL_STOCK_CRITICO), con el peor stock y el último evento.",
                "pkg_rep_control.c03", true, true),
        new ReporteDef("C04", CategoriaReporte.CONTROL, "Control de diferencias de caja",
                "Faltantes y sobrantes por cajero registrados por el trigger TRG_CTRL_CAJA_DIFERENCIA, con semáforo.",
                "pkg_rep_control.c04", true, true),
        new ReporteDef("C05", CategoriaReporte.CONTROL, "Control de ventas de monto atípico",
                "Ventas grandes registradas por el trigger TRG_CTRL_VENTA_ATIPICA (desde el umbral configurado), con cuántas veces superan el ticket promedio.",
                "pkg_rep_control.c05", true, true));

    private ReporteCatalogo() {
    }

    public static Optional<ReporteDef> buscar(String codigo) {
        if (codigo == null) {
            return Optional.empty();
        }
        return TODOS.stream().filter(r -> r.codigo().equalsIgnoreCase(codigo.trim())).findFirst();
    }

    /** Reportes agrupados por categoria; el vendedor solo ve los que no son exclusivos del administrador. */
    public static Map<CategoriaReporte, List<ReporteDef>> agrupados(boolean admin) {
        Map<CategoriaReporte, List<ReporteDef>> mapa = new LinkedHashMap<>();
        for (CategoriaReporte cat : CategoriaReporte.values()) {
            List<ReporteDef> lista = TODOS.stream()
                    .filter(r -> r.categoria() == cat && (admin || !r.soloAdmin()))
                    .toList();
            if (!lista.isEmpty()) {
                mapa.put(cat, lista);
            }
        }
        return mapa;
    }

    public static List<CategoriaReporte> categorias() {
        return Arrays.asList(CategoriaReporte.values());
    }
}
