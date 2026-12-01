package kevin.web.seguridad;

/** Punto de venta elegido al iniciar sesion (se guarda en la sesion web con el nombre "pv"). */
public record PuntoVentaSesion(long id, String nombre) {

    public static final String ATRIBUTO = "pv";
}
