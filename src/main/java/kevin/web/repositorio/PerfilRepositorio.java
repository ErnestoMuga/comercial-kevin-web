package kevin.web.repositorio;

import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.Timestamp;
import java.sql.Types;
import java.util.ArrayList;
import java.util.List;

import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import kevin.web.modelo.AccesoRegistro;
import kevin.web.modelo.PerfilEmpleado;

/** Acceso al paquete PKG_PERFIL: cada empleado solo consulta lo suyo. */
@Repository
public class PerfilRepositorio {

    private final JdbcTemplate jdbc;

    public PerfilRepositorio(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public PerfilEmpleado miInformacion(long idEmpleado) {
        return jdbc.execute((ConnectionCallback<PerfilEmpleado>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_perfil.mi_informacion(?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.registerOutParameter(2, Types.REF_CURSOR);
                cs.execute();
                try (ResultSet rs = (ResultSet) cs.getObject(2)) {
                    rs.next();
                    Timestamp ultimo = rs.getTimestamp("ULTIMO_ACCESO");
                    return new PerfilEmpleado(
                            rs.getLong("ID_EMPLEADO"),
                            rs.getString("DNI"),
                            rs.getString("NOMBRES"),
                            rs.getString("APELLIDOS"),
                            rs.getString("TELEFONO"),
                            rs.getString("USUARIO"),
                            rs.getString("ROL"),
                            rs.getString("ESTADO"),
                            ultimo == null ? null : ultimo.toLocalDateTime());
                }
            }
        });
    }

    /** Ultimos 10 intentos de ingreso del empleado (solo fecha y resultado). */
    public List<AccesoRegistro> misAccesos(long idEmpleado) {
        return jdbc.execute((ConnectionCallback<List<AccesoRegistro>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_perfil.mis_accesos(?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.registerOutParameter(2, Types.REF_CURSOR);
                cs.execute();
                List<AccesoRegistro> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(2)) {
                    while (rs.next()) {
                        lista.add(new AccesoRegistro(0, rs.getTimestamp("FECHA").toLocalDateTime(),
                                null, rs.getString("RESULTADO"), null));
                    }
                }
                return lista;
            }
        });
    }
}
