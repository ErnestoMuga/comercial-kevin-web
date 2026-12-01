package kevin.web.modelo;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/** Caja abierta de un punto de venta con los totales en vivo (PKG_CAJA.ACTUAL). */
public record CajaActual(long id, long idEmpleado, String cajero, boolean esMia, String puntoVenta,
                         LocalDateTime apertura, BigDecimal inicial, int numVentas,
                         BigDecimal efectivo, BigDecimal tarjeta, BigDecimal yapePlin, BigDecimal transferencia,
                         BigDecimal esperado, BigDecimal totalVentas) { }
