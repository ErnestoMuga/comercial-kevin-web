package kevin.util;

import java.sql.SQLException;

/** Convierte las excepciones de Oracle en mensajes legibles para el usuario. */
public final class Errores {

    private Errores() { }

    public static String mensaje(SQLException e) {
        if (e instanceof ConfiguracionException) {
            return e.getMessage();
        }

        String texto = e.getMessage() == null ? "" : e.getMessage();
        int salto = texto.indexOf('\n');
        String primeraLinea = salto >= 0 ? texto.substring(0, salto) : texto;
        int codigo = e.getErrorCode();

        // Errores de negocio lanzados desde PL/SQL (ORA-20000 a ORA-20999)
        if (codigo >= 20000 && codigo <= 20999) {
            return primeraLinea.replaceFirst("^ORA-\\d+:\\s*", "").trim();
        }

        // Usuario o clave de Oracle incorrectos
        if (codigo == 1017) {
            return "El usuario o la clave de Oracle son incorrectos.\n"
                 + "Revisa db.usuario y db.clave en config.properties.";
        }

        // El servicio (base de datos) no existe en el servidor
        if (codigo == 12514 || texto.contains("ORA-12514")) {
            return "El servidor " + Configuracion.servidor() + " no tiene el servicio \""
                 + Configuracion.servicio() + "\".\nRevisa db.servicio en config.properties.";
        }

        // No se pudo llegar al servidor
        if (codigo == 17002 || codigo == 12541 || codigo == 12170 || codigo == 12545
                || texto.contains("Network Adapter") || texto.contains("Connection refused")
                || texto.contains("timed out") || texto.contains("IO Error") || texto.contains("Io exception")) {
            return "No se pudo conectar con Oracle en " + Configuracion.servidor() + ".\n\n"
                 + "• Verifica que la computadora servidor esté encendida y con Oracle iniciado.\n"
                 + "• Revisa db.host y db.puerto en config.properties.\n"
                 + "• Revisa que el Firewall del servidor permita el puerto " + Configuracion.puerto() + ".";
        }

        // Falta el esquema o el permiso EXECUTE sobre los paquetes
        if (texto.contains("PLS-00201") || texto.contains("ORA-00942")) {
            return "No se encuentra el sistema en la base de datos o falta un permiso.\n"
                 + "Revisa db.esquema en config.properties y que el usuario \"" + Configuracion.usuario()
                 + "\" tenga permiso EXECUTE sobre los paquetes.";
        }

        return "Error de base de datos: " + primeraLinea;
    }
}
