package kevin.web.modelo;

import java.math.BigDecimal;

/** Un producto vendido (PKG_VENTA.DETALLE). */
public record LineaVenta(String codigo, String nombre, String unidad, BigDecimal cantidad,
                         BigDecimal precioUnitario, BigDecimal subtotal) { }
