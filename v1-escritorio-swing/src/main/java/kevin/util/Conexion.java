package kevin.util;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;
import java.sql.Statement;
import java.util.Properties;

/**
 * Conexion a Oracle. Los datos (servidor, puerto, usuario, clave) se leen de config.properties.
 * Con un usuario limitado (por ejemplo KEVIN_APP) se indica db.esquema=KEVIN y toda la
 * aplicacion trabaja sobre los paquetes del esquema KEVIN.
 */
public final class Conexion {

    private Conexion() { }

    /** Operacion que se ejecuta dentro de una transaccion. */
    @FunctionalInterface
    public interface Operacion<T> {
        T ejecutar(Connection cn) throws SQLException;
    }

    /**
     * Abre una conexion, ejecuta la operacion y hace COMMIT.
     * Si algo falla hace ROLLBACK y relanza la excepcion.
     */
    public static <T> T transaccion(Operacion<T> operacion) throws SQLException {
        try (Connection cn = abrir()) {
            try {
                T resultado = operacion.ejecutar(cn);
                cn.commit();
                return resultado;
            } catch (SQLException | RuntimeException e) {
                cn.rollback();
                throw e;
            }
        }
    }

    private static Connection abrir() throws SQLException {
        if (!Configuracion.cargada()) {
            throw new ConfiguracionException(
                    "No se encontró el archivo config.properties.\n"
                  + "Debe estar en la misma carpeta que el programa.");
        }

        Properties propiedades = new Properties();
        propiedades.setProperty("user", Configuracion.usuario());
        propiedades.setProperty("password", Configuracion.clave());
        // Si el servidor no responde, falla en 5 segundos en vez de quedarse esperando
        propiedades.setProperty("oracle.net.CONNECT_TIMEOUT", "5000");

        Connection cn = DriverManager.getConnection(Configuracion.url(), propiedades);
        try {
            String esquema = Configuracion.esquema();
            if (!esquema.isEmpty()) {
                if (!esquema.matches("[A-Za-z][A-Za-z0-9_$#]*")) {
                    throw new ConfiguracionException("El valor de db.esquema en config.properties no es válido.");
                }
                try (Statement st = cn.createStatement()) {
                    st.execute("ALTER SESSION SET CURRENT_SCHEMA = " + esquema);
                }
            }
            cn.setAutoCommit(false);
            return cn;
        } catch (SQLException | RuntimeException e) {
            cn.close();
            throw e;
        }
    }
}
