package kevin.web.modelo;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/** Cabecera de una venta (PKG_VENTA.CABECERA). */
public record VentaCabecera(long id, LocalDateTime fecha, String tipoComprobante, String serie, long numero,
                            String tipoDocumento, String numeroDocumento, String cliente, String direccion,
                            String vendedor, BigDecimal subtotal, BigDecimal igv, BigDecimal total,
                            String medioPago, BigDecimal montoRecibido, BigDecimal vuelto,
                            String estado, String motivoAnulacion) {

    public boolean anulada() {
        return "ANULADA".equals(estado);
    }

    public String comprobante() {
        return serie + "-" + String.format("%08d", numero);
    }
}
