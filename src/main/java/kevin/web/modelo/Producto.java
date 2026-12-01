package kevin.web.modelo;

import java.math.BigDecimal;

import kevin.web.util.Formato;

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

    public String precioTexto() {
        return Formato.dinero(precio);
    }

    public String stockTexto() {
        return Formato.cantidad(stockActual);
    }

    public String stockMinimoTexto() {
        return Formato.cantidad(stockMinimo);
    }
}
