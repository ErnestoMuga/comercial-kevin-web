package kevin.web.modelo;

public record Categoria(long id, String nombre, String estado, int productosActivos) {

    public boolean activa() {
        return "A".equals(estado);
    }
}
