package kevin.util;

import java.sql.SQLException;

/** Problema con el archivo config.properties (falta o tiene un valor invalido). */
@SuppressWarnings("serial")
public class ConfiguracionException extends SQLException {

    public ConfiguracionException(String mensaje) {
        super(mensaje);
    }
}
