package kevin.web.modelo;

import java.math.BigDecimal;

public record ProductoVendido(String codigo, String nombre, String unidad, BigDecimal cantidad, BigDecimal importe) { }
