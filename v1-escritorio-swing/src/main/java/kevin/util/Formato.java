package kevin.util;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;

/** Utilidades para leer y mostrar numeros, fechas y textos. */
public final class Formato {

    public static final DateTimeFormatter FECHA = DateTimeFormatter.ofPattern("dd/MM/yyyy");
    public static final DateTimeFormatter FECHA_HORA = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm");

    private Formato() { }

    /** Convierte texto a BigDecimal (acepta coma o punto). Devuelve null si no es valido. */
    public static BigDecimal aDecimal(String texto) {
        if (texto == null || texto.trim().isEmpty()) {
            return null;
        }
        try {
            return new BigDecimal(texto.trim().replace(',', '.'));
        } catch (NumberFormatException e) {
            return null;
        }
    }

    /** Dinero con 2 decimales: 4.2 -> "4.20" */
    public static String dinero(BigDecimal valor) {
        return valor.setScale(2, RoundingMode.HALF_UP).toPlainString();
    }

    /** Cantidad sin ceros sobrantes: 100.000 -> "100", 2.500 -> "2.5" */
    public static String cantidad(BigDecimal valor) {
        return valor.stripTrailingZeros().toPlainString();
    }

    public static String fechaHora(LocalDateTime fecha) {
        return fecha == null ? "" : FECHA_HORA.format(fecha);
    }

    /** EFECTIVO -> "Efectivo", YAPE_PLIN -> "Yape / Plin", etc. */
    public static String medioPago(String codigo) {
        if (codigo == null) {
            return "";
        }
        return switch (codigo) {
            case "EFECTIVO" -> "Efectivo";
            case "TARJETA" -> "Tarjeta";
            case "YAPE_PLIN" -> "Yape / Plin";
            case "TRANSFERENCIA" -> "Transferencia";
            default -> codigo;
        };
    }
}
