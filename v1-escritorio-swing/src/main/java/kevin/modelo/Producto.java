package kevin.modelo;

import java.math.BigDecimal;

public record Producto(long id, String codigo, String nombre, long idCategoria, String categoria,
                       String unidad, BigDecimal precio, BigDecimal stockActual,
                       BigDecimal stockMinimo, boolean bajoStock, String estado) {

    public boolean activo() {
        return "A".equals(estado);
    }

    /** true si se vende por peso (KG), false si es por unidad. */
    public boolean porPeso() {
        return "KG".equals(unidad);
    }
}
