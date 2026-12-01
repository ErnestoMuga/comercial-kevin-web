package kevin.web.modelo;

import java.time.LocalDateTime;

/** Un intento de inicio de sesion (PKG_AUDITORIA.LISTAR_ACCESOS). */
public record AccesoRegistro(long id, LocalDateTime fecha, String usuario, String resultado, String origen) {

    public String texto() {
        return switch (resultado) {
            case "EXITO" -> "Ingreso correcto";
            case "CLAVE_INCORRECTA" -> "Contraseña incorrecta";
            case "USUARIO_INEXISTENTE" -> "Usuario inexistente";
            case "USUARIO_INACTIVO" -> "Usuario inactivo";
            case "CUENTA_BLOQUEADA" -> "Intento con cuenta bloqueada";
            case "BLOQUEO_APLICADO" -> "Cuenta bloqueada";
            default -> resultado;
        };
    }

    public boolean exito() {
        return "EXITO".equals(resultado);
    }
}
