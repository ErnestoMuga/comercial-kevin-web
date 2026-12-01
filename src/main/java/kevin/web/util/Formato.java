package kevin.web.util;

import java.math.BigDecimal;
import java.math.RoundingMode;

/** Utilidades para leer y mostrar numeros. */
public final class Formato {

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
}
