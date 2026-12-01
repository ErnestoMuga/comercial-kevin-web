package kevin.dao;

import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;
import java.util.ArrayList;
import java.util.List;

import kevin.modelo.EmpleadoDetalle;
import kevin.util.Conexion;
import kevin.util.Sesion;

public final class EmpleadoDAO {

    private EmpleadoDAO() { }

    private static long yo() {
        return Sesion.actual().id();
    }

    /** Solo ADMIN. rol = null para todos los roles. */
    public static List<EmpleadoDetalle> listar(String texto, String rol, boolean soloActivos) throws SQLException {
        return Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_empleado.listar(?, ?, ?, ?, ?)}")) {
                cs.setLong(1, yo());
                cs.setString(2, texto);
                cs.setString(3, rol);
                cs.setString(4, soloActivos ? "S" : "N");
                cs.registerOutParameter(5, Types.REF_CURSOR);
                cs.execute();

                List<EmpleadoDetalle> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(5)) {
                    while (rs.next()) {
                        lista.add(new EmpleadoDetalle(
                                rs.getLong("ID_EMPLEADO"),
                                rs.getString("DNI"),
                                rs.getString("NOMBRES"),
                                rs.getString("APELLIDOS"),
                                rs.getString("TELEFONO"),
                                rs.getString("USUARIO"),
                                rs.getString("ROL"),
                                rs.getString("ESTADO")));
                    }
                }
                return lista;
            }
        });
    }

    public static long insertar(String dni, String nombres, String apellidos, String telefono,
                                String usuario, String clave, String rol) throws SQLException {
        return Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_empleado.insertar(?, ?, ?, ?, ?, ?, ?, ?, ?)}")) {
                cs.setLong(1, yo());
                cs.setString(2, dni);
                cs.setString(3, nombres);
                cs.setString(4, apellidos);
                cs.setString(5, telefono);
                cs.setString(6, usuario);
                cs.setString(7, clave);
                cs.setString(8, rol);
                cs.registerOutParameter(9, Types.NUMERIC);
                cs.execute();
                return cs.getLong(9);
            }
        });
    }

    public static void actualizar(long id, String nombres, String apellidos, String telefono,
                                  String rol) throws SQLException {
        Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_empleado.actualizar(?, ?, ?, ?, ?, ?)}")) {
                cs.setLong(1, yo());
                cs.setLong(2, id);
                cs.setString(3, nombres);
                cs.setString(4, apellidos);
                cs.setString(5, telefono);
                cs.setString(6, rol);
                cs.execute();
                return null;
            }
        });
    }

    /** estado: "A" (activar) o "I" (desactivar). */
    public static void cambiarEstado(long id, String estado) throws SQLException {
        Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_empleado.cambiar_estado(?, ?, ?)}")) {
                cs.setLong(1, yo());
                cs.setLong(2, id);
                cs.setString(3, estado);
                cs.execute();
                return null;
            }
        });
    }

    /** El ADMIN define una contraseña nueva para otro empleado. */
    public static void restablecerClave(long id, String claveNueva) throws SQLException {
        Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_empleado.restablecer_clave(?, ?, ?)}")) {
                cs.setLong(1, yo());
                cs.setLong(2, id);
                cs.setString(3, claveNueva);
                cs.execute();
                return null;
            }
        });
    }

    /** Cambia la contraseña del empleado que tiene la sesion iniciada. */
    public static void cambiarMiClave(String claveActual, String claveNueva) throws SQLException {
        Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_empleado.cambiar_mi_clave(?, ?, ?)}")) {
                cs.setLong(1, yo());
                cs.setString(2, claveActual);
                cs.setString(3, claveNueva);
                cs.execute();
                return null;
            }
        });
    }
}
