package kevin.web.modelo;

import java.math.BigDecimal;

public record TotalVendedor(String vendedor, int ventas, BigDecimal total, BigDecimal ticketPromedio) { }
