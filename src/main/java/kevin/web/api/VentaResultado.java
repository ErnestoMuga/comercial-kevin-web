package kevin.web.api;

import java.math.BigDecimal;

public record VentaResultado(long idVenta, String serie, long numero, BigDecimal total, String ticket) { }
