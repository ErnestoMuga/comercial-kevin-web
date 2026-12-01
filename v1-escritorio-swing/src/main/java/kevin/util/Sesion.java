package kevin.util;

import kevin.modelo.Empleado;

/** Guarda al empleado que inicio sesion. */
public final class Sesion {

    private static Empleado actual;

    private Sesion() { }

    public static void iniciar(Empleado empleado) {
        actual = empleado;
    }

    public static void cerrar() {
        actual = null;
    }

    public static Empleado actual() {
        return actual;
    }

    public static boolean esAdmin() {
        return actual != null && actual.esAdmin();
    }
}
