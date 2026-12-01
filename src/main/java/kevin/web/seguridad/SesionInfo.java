package kevin.web.seguridad;

import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;

/** Cuando inicio sesion el usuario y cuantos segundos lleva activo (para el reloj del menu de usuario). */
public record SesionInfo(long segundos, String inicioTexto) {

    public static final String ATRIBUTO = "inicioSesion";

    private static final ZoneId LIMA = ZoneId.of("America/Lima");
    private static final DateTimeFormatter FORMATO = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm");

    /** inicioMillis = momento del ingreso, guardado en la sesion web. */
    public static SesionInfo desde(long inicioMillis) {
        long segundos = Math.max(0, (System.currentTimeMillis() - inicioMillis) / 1000);
        return new SesionInfo(segundos, FORMATO.format(Instant.ofEpochMilli(inicioMillis).atZone(LIMA)));
    }
}
