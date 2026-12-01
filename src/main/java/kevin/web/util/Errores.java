package kevin.web.util;

import java.sql.SQLException;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

/** Convierte las excepciones de Oracle en mensajes legibles para el usuario. */
@Component
public class Errores {

    private final String host;
    private final String puerto;
    private final String servicio;
    private final String usuario;

    public Errores(@Value("${db.host}") String host,
                   @Value("${db.puerto}") String puerto,
                   @Value("${db.servicio}") String servicio,
                   @Value("${db.usuario}") String usuario) {
        this.host = host;
        this.puerto = puerto;
        this.servicio = servicio;
        this.usuario = usuario;
    }

    /** Busca la SQLException original dentro de la cadena de causas. */
    public SQLException sql(Throwable error) {
        Throwable actual = error;
        int saltos = 0;
        while (actual != null && saltos++ < 20) {
            if (actual instanceof SQLException sqlException) {
                return sqlException;
            }
            actual = actual.getCause();
        }
        return null;
    }

    /** Codigo ORA- del error (0 si no hay SQLException). */
    public int codigo(Throwable error) {
        SQLException e = sql(error);
        return e == null ? 0 : e.getErrorCode();
    }

    public String mensaje(Throwable error) {
        SQLException e = sql(error);
        if (e == null) {
            return "Ocurrió un error inesperado: " + (error.getMessage() == null ? error.getClass().getSimpleName() : error.getMessage());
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
            return "El usuario o la clave de Oracle son incorrectos. Revisa db.usuario y db.clave en application.properties.";
        }

        // El servicio (base de datos) no existe en el servidor
        if (codigo == 12514 || texto.contains("ORA-12514")) {
            return "El servidor " + host + ":" + puerto + " no tiene el servicio \"" + servicio
                 + "\". Revisa db.servicio en application.properties.";
        }

        // No se pudo llegar al servidor
        if (codigo == 17002 || codigo == 12541 || codigo == 12170 || codigo == 12545
                || texto.contains("Network Adapter") || texto.contains("Connection refused")
                || texto.contains("timed out") || texto.contains("IO Error") || texto.contains("Io exception")
                || texto.contains("Connection is not available") || texto.contains("Failed to obtain JDBC Connection")) {
            return "No se pudo conectar con Oracle en " + host + ":" + puerto + ". Verifica que el servidor esté encendido "
                 + "con Oracle iniciado, y revisa db.host y db.puerto en application.properties.";
        }

        // Falta el esquema o el permiso EXECUTE sobre los paquetes
        if (texto.contains("PLS-00201") || texto.contains("ORA-00942") || texto.contains("ORA-01435")) {
            return "No se encuentra el sistema en la base de datos o falta un permiso. Revisa db.esquema y que el usuario \""
                 + usuario + "\" tenga permiso EXECUTE sobre los paquetes.";
        }

        return "Error de base de datos: " + primeraLinea;
    }
}
