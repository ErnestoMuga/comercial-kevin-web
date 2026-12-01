package kevin.modelo;

public record Categoria(long id, String nombre, String estado, int productosActivos) {

    /** Opcion "sin filtro" para los combos de busqueda (id = 0). */
    public static final Categoria TODAS = new Categoria(0, "Todas las categorías", "A", 0);

    @Override
    public String toString() {
        return nombre;
    }
}
