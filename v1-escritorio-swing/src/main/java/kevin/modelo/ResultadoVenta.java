package kevin.modelo;

import java.math.BigDecimal;

/** Datos devueltos por Oracle al registrar una venta. */
public record ResultadoVenta(long idVenta, String serie, long numero, BigDecimal total) { }
