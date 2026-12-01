package kevin.web.modelo;

import java.time.LocalDateTime;

/** Datos del propio empleado (PKG_PERFIL.MI_INFORMACION). */
public record PerfilEmpleado(long id, String dni, String nombres, String apellidos, String telefono,
                             String usuario, String rol, String estado, LocalDateTime ultimoAcceso) {

    public String nombreCompleto() {
        return nombres + " " + apellidos;
    }

    public String rolTexto() {
        return "ADMIN".equals(rol) ? "Administrador" : "Vendedor";
    }

    public boolean activo() {
        return "A".equals(estado);
    }
}
