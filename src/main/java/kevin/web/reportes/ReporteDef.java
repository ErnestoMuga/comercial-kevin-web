package kevin.web.reportes;

/**
 * Definicion de un reporte.
 *
 * @param procedimiento nombre del procedimiento de Oracle, por ejemplo {@code pkg_rep_basicos.b01}
 * @param usaFechas     si el reporte usa el rango Desde / Hasta
 * @param soloAdmin     si solo el administrador puede verlo
 */
public record ReporteDef(String codigo, CategoriaReporte categoria, String titulo, String descripcion,
                         String procedimiento, boolean usaFechas, boolean soloAdmin) {

    /** Llamada JDBC: todos los reportes reciben (empleado, desde, hasta) y devuelven un cursor. */
    public String llamada() {
        return "{call " + procedimiento + "(?, ?, ?, ?)}";
    }

    /** Nombre sugerido para el archivo PDF descargado. */
    public String nombreArchivo() {
        return "reporte_" + codigo.toLowerCase() + ".pdf";
    }
}
