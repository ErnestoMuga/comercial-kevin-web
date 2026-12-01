package kevin.modelo;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/** Una fila del historial de ventas. */
public record VentaResumen(long id, LocalDateTime fecha, String tipoComprobante, String comprobante,
                           String cliente, String vendedor, BigDecimal total, String medioPago,
                           String estado) {

    public boolean anulada() {
        return "ANULADA".equals(estado);
    }
}
