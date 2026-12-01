package kevin.modelo;

public record Empleado(long id, String nombre, String rol) {

    public boolean esAdmin() {
        return "ADMIN".equals(rol);
    }
}
