package kevin.web.modelo;

import java.time.LocalDateTime;

/** Un cambio registrado por los triggers de auditoria (PKG_AUDITORIA.LISTAR_CAMBIOS). */
public record CambioAuditoria(long id, LocalDateTime fecha, String usuario, String nombre, String tabla,
                              String referencia, String accion, String campo, String valorAnterior,
                              String valorNuevo, String origen, String usuarioBd) {

    /** true si alguien modifico la tabla sin pasar por el sistema (directo en la base de datos). */
    public boolean directo() {
        return usuario != null && usuario.startsWith("(");
    }
}
