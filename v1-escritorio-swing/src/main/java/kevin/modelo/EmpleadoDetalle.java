package kevin.modelo;

/** Datos de un empleado para la pantalla de administracion. */
public record EmpleadoDetalle(long id, String dni, String nombres, String apellidos, String telefono,
                              String usuario, String rol, String estado) {

    public boolean activo() {
        return "A".equals(estado);
    }

    public boolean esAdmin() {
        return "ADMIN".equals(rol);
    }

    public String nombreCompleto() {
        return nombres + " " + apellidos;
    }
}
