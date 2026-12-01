package kevin.web.reportes;

import java.math.BigDecimal;
import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.ResultSetMetaData;
import java.sql.Types;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

/** Ejecuta los 35 reportes de Oracle. Todos tienen la misma forma: (empleado, desde, hasta, cursor). */
@Repository
public class ReportePdfRepositorio {

    /** Maximo de filas que se llevan al PDF (protege la memoria del servidor). */
    public static final int MAX_FILAS = 2000;

    private final JdbcTemplate jdbc;

    public ReportePdfRepositorio(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @Transactional
    public TablaReporte ejecutar(ReporteDef def, long idEmpleado, LocalDate desde, LocalDate hasta) {
        return jdbc.execute((ConnectionCallback<TablaReporte>) cn -> {
            try (CallableStatement cs = cn.prepareCall(def.llamada())) {
                cs.setLong(1, idEmpleado);
                if (desde == null) {
                    cs.setNull(2, Types.DATE);
                } else {
                    cs.setDate(2, java.sql.Date.valueOf(desde));
                }
                if (hasta == null) {
                    cs.setNull(3, Types.DATE);
                } else {
                    cs.setDate(3, java.sql.Date.valueOf(hasta));
                }
                cs.registerOutParameter(4, Types.REF_CURSOR);
                cs.execute();
                try (ResultSet rs = (ResultSet) cs.getObject(4)) {
                    return leer(rs);
                }
            }
        });
    }

    private TablaReporte leer(ResultSet rs) throws java.sql.SQLException {
        ResultSetMetaData md = rs.getMetaData();
        int n = md.getColumnCount();
        List<String> columnas = new ArrayList<>();
        List<Integer> tipos = new ArrayList<>();
        for (int i = 1; i <= n; i++) {
            columnas.add(md.getColumnLabel(i));
            tipos.add(md.getColumnType(i));
        }
        List<List<Object>> filas = new ArrayList<>();
        boolean truncada = false;
        while (rs.next()) {
            if (filas.size() >= MAX_FILAS) {
                truncada = true;
                break;
            }
            List<Object> fila = new ArrayList<>(n);
            for (int i = 1; i <= n; i++) {
                fila.add(valor(rs, i, tipos.get(i - 1)));
            }
            filas.add(fila);
        }
        return new TablaReporte(columnas, tipos, filas, truncada);
    }

    private Object valor(ResultSet rs, int i, int tipo) throws java.sql.SQLException {
        if (tipo == Types.NUMERIC || tipo == Types.DECIMAL || tipo == Types.INTEGER || tipo == Types.BIGINT
                || tipo == Types.SMALLINT || tipo == Types.TINYINT || tipo == Types.DOUBLE
                || tipo == Types.FLOAT || tipo == Types.REAL) {
            return rs.getBigDecimal(i);
        }
        if (tipo == Types.DATE || tipo == Types.TIMESTAMP) {
            return rs.getTimestamp(i);
        }
        return rs.getString(i);
    }
}
