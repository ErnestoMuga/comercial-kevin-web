package kevin.web.controlador;

import kevin.web.modelo.Producto;
import kevin.web.util.Formato;

/** Datos del formulario de producto. Los numeros llegan como texto y se validan al guardar. */
public class ProductoForm {

    private Long id;
    private String codigo;
    private String nombre;
    private Long idCategoria;
    private String unidad = "UND";
    private String precio;
    private String stockMinimo = "0";

    public static ProductoForm de(Producto p) {
        ProductoForm f = new ProductoForm();
        f.id = p.id();
        f.codigo = p.codigo();
        f.nombre = p.nombre();
        f.idCategoria = p.idCategoria();
        f.unidad = p.unidad();
        f.precio = Formato.dinero(p.precio());
        f.stockMinimo = Formato.cantidad(p.stockMinimo());
        return f;
    }

    public Long getId() {
        return id;
    }

    public void setId(Long id) {
        this.id = id;
    }

    public String getCodigo() {
        return codigo;
    }

    public void setCodigo(String codigo) {
        this.codigo = codigo;
    }

    public String getNombre() {
        return nombre;
    }

    public void setNombre(String nombre) {
        this.nombre = nombre;
    }

    public Long getIdCategoria() {
        return idCategoria;
    }

    public void setIdCategoria(Long idCategoria) {
        this.idCategoria = idCategoria;
    }

    public String getUnidad() {
        return unidad;
    }

    public void setUnidad(String unidad) {
        this.unidad = unidad;
    }

    public String getPrecio() {
        return precio;
    }

    public void setPrecio(String precio) {
        this.precio = precio;
    }

    public String getStockMinimo() {
        return stockMinimo;
    }

    public void setStockMinimo(String stockMinimo) {
        this.stockMinimo = stockMinimo;
    }
}
