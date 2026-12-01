package kevin.web.repositorio;

import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.Timestamp;
import java.sql.Types;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import kevin.web.modelo.AccesoRegistro;
import kevin.web.modelo.CambioAuditoria;

/** Consultas del paquete PKG_AUDITORIA (solo lectura; solo el ADMIN puede usarlas). */
@Repository
public class AuditoriaRepositorio {

    private final JdbcTemplate jdbc;

    public AuditoriaRepositorio(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    private static LocalDateTime fecha(ResultSet rs, String columna) throws java.sql.SQLException {
        Timestamp t = rs.getTimestamp(columna);
        return t == null ? null : t.toLocalDateTime();
    }

    private static void fechaOpcional(CallableStatement cs, int indice, LocalDate d) throws java.sql.SQLException {
        cs.setDate(indice, d == null ? null : java.sql.Date.valueOf(d));
    }

    public List<CambioAuditoria> cambios(long idEmpleado, LocalDate desde, LocalDate hasta, String tabla) {
        return jdbc.execute((ConnectionCallback<List<CambioAuditoria>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_auditoria.listar_cambios(?, ?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                fechaOpcional(cs, 2, desde);
                fechaOpcional(cs, 3, hasta);
                cs.setString(4, tabla);
                cs.registerOutParameter(5, Types.REF_CURSOR);
                cs.execute();

                List<CambioAuditoria> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(5)) {
                    while (rs.next()) {
                        lista.add(new CambioAuditoria(
                                rs.getLong("ID_AUDITORIA"),
                                fecha(rs, "FECHA"),
                                rs.getString("USUARIO"),
                                rs.getString("NOMBRE"),
                                rs.getString("TABLA"),
                                rs.getString("REFERENCIA"),
                                rs.getString("ACCION"),
                                rs.getString("CAMPO"),
                                rs.getString("VALOR_ANTERIOR"),
                                rs.getString("VALOR_NUEVO"),
                                rs.getString("ORIGEN"),
                                rs.getString("USUARIO_BD")));
                    }
                }
                return lista;
            }
        });
    }

    public List<AccesoRegistro> accesos(long idEmpleado, LocalDate desde, LocalDate hasta, String resultado) {
        return jdbc.execute((ConnectionCallback<List<AccesoRegistro>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_auditoria.listar_accesos(?, ?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                fechaOpcional(cs, 2, desde);
                fechaOpcional(cs, 3, hasta);
                cs.setString(4, resultado);
                cs.registerOutParameter(5, Types.REF_CURSOR);
                cs.execute();

                List<AccesoRegistro> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(5)) {
                    while (rs.next()) {
                        lista.add(new AccesoRegistro(
                                rs.getLong("ID_ACCESO"),
                                fecha(rs, "FECHA"),
                                rs.getString("USUARIO"),
                                rs.getString("RESULTADO"),
                                rs.getString("ORIGEN")));
                    }
                }
                return lista;
            }
        });
    }
}
