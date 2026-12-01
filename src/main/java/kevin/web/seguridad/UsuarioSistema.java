package kevin.web.seguridad;

/** Empleado que inicio sesion (se guarda en la sesion web). */
public record UsuarioSistema(long id, String usuario, String nombre, String rol) {

    public boolean admin() {
        return "ADMIN".equals(rol);
    }
}
