package kevin.web.reportes;

import java.util.List;

/**
 * Resultado de un reporte ya leido de Oracle: los titulos salen de los alias de la consulta.
 *
 * @param tipos    tipo JDBC de cada columna (java.sql.Types)
 * @param truncada true si habia mas filas que el maximo permitido
 */
public record TablaReporte(List<String> columnas, List<Integer> tipos, List<List<Object>> filas, boolean truncada) {
}
