package kevin.web.repositorio;

import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.Types;
import java.util.ArrayList;
import java.util.List;

import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import kevin.web.modelo.EmpleadoDetalle;

/** Acceso al paquete PKG_EMPLEADO. Casi todo es solo para ADMIN (lo valida Oracle). */
@Repository
public class EmpleadoRepositorio {

    private final JdbcTemplate jdbc;

    public EmpleadoRepositorio(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** rol = null para todos los roles. */
    public List<EmpleadoDetalle> listar(long idEmpleado, String texto, String rol, boolean soloActivos) {
        return jdbc.execute((ConnectionCallback<List<EmpleadoDetalle>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_empleado.listar(?, ?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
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
                                rs.getString("ESTADO"),
                                "S".equals(rs.getString("BLOQUEADO"))));
                    }
                }
                return lista;
            }
        });
    }

    @Transactional
    public long insertar(long idEmpleado, String dni, String nombres, String apellidos, String telefono,
                         String usuario, String clave, String rol) {
        return jdbc.execute((ConnectionCallback<Long>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_empleado.insertar(?, ?, ?, ?, ?, ?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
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

    @Transactional
    public void actualizar(long idEmpleado, long id, String nombres, String apellidos, String telefono, String rol) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_empleado.actualizar(?, ?, ?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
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

    /** estado: "A" (activar) o "I" (desactivar). Oracle no deja desactivar la propia cuenta. */
    @Transactional
    public void cambiarEstado(long idEmpleado, long id, String estado) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_empleado.cambiar_estado(?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, id);
                cs.setString(3, estado);
                cs.execute();
                return null;
            }
        });
    }

    /** Solo ADMIN: quita el bloqueo por intentos fallidos. */
    @Transactional
    public void desbloquear(long idEmpleado, long id) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_empleado.desbloquear(?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, id);
                cs.execute();
                return null;
            }
        });
    }

    /** El ADMIN define una clave nueva para otro empleado. */
    @Transactional
    public void restablecerClave(long idEmpleado, long id, String claveNueva) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_empleado.restablecer_clave(?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, id);
                cs.setString(3, claveNueva);
                cs.execute();
                return null;
            }
        });
    }

    /** Cada empleado cambia su propia clave. */
    @Transactional
    public void cambiarMiClave(long idEmpleado, String claveActual, String claveNueva) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_empleado.cambiar_mi_clave(?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setString(2, claveActual);
                cs.setString(3, claveNueva);
                cs.execute();
                return null;
            }
        });
    }
}
