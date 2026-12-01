package kevin.util;

import java.io.IOException;
import java.io.Reader;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.List;
import java.util.Properties;

/**
 * Lee los datos de conexion desde el archivo config.properties.
 *
 * Se busca, en este orden:
 *   1. la ruta indicada con -Dkevin.config=...
 *   2. la carpeta desde la que se ejecuta el programa
 *   3. la carpeta donde esta el .jar (o las clases compiladas)
 */
public final class Configuracion {

    private static final Properties PROPS = new Properties();
    private static String origen = null;

    static {
        cargar();
    }

    private Configuracion() { }

    private static void cargar() {
        List<Path> candidatos = new ArrayList<>();

        String explicita = System.getProperty("kevin.config");
        if (explicita != null && !explicita.isBlank()) {
            candidatos.add(Paths.get(explicita));
        }
        candidatos.add(Paths.get("config.properties").toAbsolutePath());
        try {
            Path ubicacion = Paths.get(Configuracion.class.getProtectionDomain()
                    .getCodeSource().getLocation().toURI());
            Path carpeta = Files.isDirectory(ubicacion) ? ubicacion : ubicacion.getParent();
            if (carpeta != null) {
                candidatos.add(carpeta.resolve("config.properties"));
            }
        } catch (Exception ignorada) {
            // si no se puede determinar la ubicacion se usan solo los candidatos anteriores
        }

        for (Path ruta : candidatos) {
            if (Files.isRegularFile(ruta)) {
                try (Reader lector = Files.newBufferedReader(ruta, StandardCharsets.UTF_8)) {
                    PROPS.load(lector);
                    origen = ruta.toString();
                    return;
                } catch (IOException e) {
                    // se intenta con el siguiente candidato
                }
            }
        }
    }

    private static String valor(String clave, String porDefecto) {
        String v = PROPS.getProperty(clave);
        return (v == null || v.isBlank()) ? porDefecto : v.trim();
    }

    /** true si se encontro y leyo config.properties. */
    public static boolean cargada() {
        return origen != null;
    }

    /** Ruta del archivo leido (o null si no se encontro). */
    public static String origen() {
        return origen;
    }

    public static String host() {
        return valor("db.host", "localhost");
    }

    public static String puerto() {
        return valor("db.puerto", "1521");
    }

    public static String servicio() {
        return valor("db.servicio", "XEPDB1");
    }

    public static String usuario() {
        return valor("db.usuario", "kevin");
    }

    /** La clave se devuelve tal cual (sin recortar espacios). */
    public static String clave() {
        String v = PROPS.getProperty("db.clave");
        return v == null ? "" : v;
    }

    /** Esquema dueno de las tablas y paquetes. Vacio si el usuario es el mismo dueno. */
    public static String esquema() {
        return valor("db.esquema", "");
    }

    public static String url() {
        return "jdbc:oracle:thin:@//" + host() + ":" + puerto() + "/" + servicio();
    }

    /** host:puerto, para mostrar en pantalla y en los mensajes de error. */
    public static String servidor() {
        return host() + ":" + puerto();
    }
}
