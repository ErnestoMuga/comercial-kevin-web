package kevin.web.modelo;

import java.math.BigDecimal;

public record ProductoStockBajo(String codigo, String nombre, String unidad, BigDecimal stockActual, BigDecimal stockMinimo) {

    public boolean agotado() {
        return stockActual.signum() <= 0;
    }
}
