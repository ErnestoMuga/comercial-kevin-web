package kevin.web.modelo;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.LocalDate;

public record VentaDia(LocalDate dia, int ventas, BigDecimal total, int anuladas) {

    /** Ancho de la barra del grafico (0 a 100) respecto al dia con mas ventas. */
    public int porcentaje(BigDecimal maximo) {
        if (maximo == null || maximo.signum() <= 0) {
            return 0;
        }
        return total.multiply(BigDecimal.valueOf(100)).divide(maximo, 0, RoundingMode.HALF_UP).intValue();
    }
}
