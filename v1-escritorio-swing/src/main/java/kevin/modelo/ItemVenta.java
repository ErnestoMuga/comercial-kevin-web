package kevin.modelo;

import java.math.BigDecimal;

/** Producto y cantidad que se envian al registrar una venta. */
public record ItemVenta(long idProducto, BigDecimal cantidad) { }
