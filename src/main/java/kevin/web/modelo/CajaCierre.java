package kevin.web.modelo;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/** Una caja (abierta o cerrada) del historial (PKG_CAJA.LISTAR / OBTENER). */
public record CajaCierre(long id, LocalDateTime apertura, LocalDateTime cierre, BigDecimal inicial,
                         Integer numVentas, BigDecimal efectivo, BigDecimal tarjeta, BigDecimal yapePlin,
                         BigDecimal transferencia, BigDecimal esperado, BigDecimal contado, BigDecimal diferencia,
                         String observacion, String estado, String cajero, String puntoVenta) {

    public boolean cerrada() {
        return "CERRADA".equals(estado);
    }

    public BigDecimal totalVentas() {
        if (!cerrada()) {
            return null;
        }
        return efectivo.add(tarjeta).add(yapePlin).add(transferencia);
    }

    /** 0 = cuadra, 1 = sobrante, -1 = faltante. */
    public int signo() {
        return diferencia == null ? 0 : diferencia.signum();
    }
}
