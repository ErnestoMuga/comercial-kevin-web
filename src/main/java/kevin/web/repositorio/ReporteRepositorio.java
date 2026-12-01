package kevin.web.repositorio;

import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import kevin.web.modelo.ProductoStockBajo;
import kevin.web.modelo.ProductoVendido;
import kevin.web.modelo.TotalMedioPago;
import kevin.web.modelo.TotalVendedor;
import kevin.web.modelo.VentaDia;

/** Consultas de PKG_REPORTE (solo ADMIN). Los calculos los hace Oracle. */
@Repository
public class ReporteRepositorio {

    @FunctionalInterface
    private interface Fila<T> {
        T mapear(ResultSet rs) throws SQLException;
    }

    private final JdbcTemplate jdbc;

    public ReporteRepositorio(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    private <T> List<T> consulta(String llamada, long idEmpleado, LocalDate desde, LocalDate hasta,
                                 Integer limite, Fila<T> fila) {
        return jdbc.execute((ConnectionCallback<List<T>>) cn -> {
            try (CallableStatement cs = cn.prepareCall(llamada)) {
                int i = 1;
                cs.setLong(i++, idEmpleado);
                if (desde != null || hasta != null || limite != null) {
                    cs.setDate(i++, desde == null ? null : java.sql.Date.valueOf(desde));
                    cs.setDate(i++, hasta == null ? null : java.sql.Date.valueOf(hasta));
                    if (limite != null) {
                        cs.setInt(i++, limite);
                    }
                }
                cs.registerOutParameter(i, Types.REF_CURSOR);
                cs.execute();
                List<T> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(i)) {
                    while (rs.next()) {
                        lista.add(fila.mapear(rs));
                    }
                }
                return lista;
            }
        });
    }

    public List<VentaDia> porDia(long idEmpleado, LocalDate desde, LocalDate hasta) {
        return consulta("{call pkg_reporte.ventas_por_dia(?, ?, ?, ?)}", idEmpleado, desde, hasta, null,
                rs -> new VentaDia(rs.getDate("DIA").toLocalDate(), rs.getInt("NUM_VENTAS"),
                        rs.getBigDecimal("TOTAL"), rs.getInt("ANULADAS")));
    }

    public List<TotalMedioPago> porMedioPago(long idEmpleado, LocalDate desde, LocalDate hasta) {
        return consulta("{call pkg_reporte.por_medio_pago(?, ?, ?, ?)}", idEmpleado, desde, hasta, null,
                rs -> new TotalMedioPago(rs.getString("MEDIO_PAGO"), rs.getInt("NUM_VENTAS"), rs.getBigDecimal("TOTAL")));
    }

    public List<TotalVendedor> porVendedor(long idEmpleado, LocalDate desde, LocalDate hasta) {
        return consulta("{call pkg_reporte.por_vendedor(?, ?, ?, ?)}", idEmpleado, desde, hasta, null,
                rs -> new TotalVendedor(rs.getString("VENDEDOR"), rs.getInt("NUM_VENTAS"),
                        rs.getBigDecimal("TOTAL"), rs.getBigDecimal("TICKET_PROMEDIO")));
    }

    public List<ProductoVendido> productosTop(long idEmpleado, LocalDate desde, LocalDate hasta, int limite) {
        return consulta("{call pkg_reporte.productos_top(?, ?, ?, ?, ?)}", idEmpleado, desde, hasta, limite,
                rs -> new ProductoVendido(rs.getString("CODIGO"), rs.getString("NOMBRE"), rs.getString("UNIDAD_MEDIDA"),
                        rs.getBigDecimal("CANTIDAD"), rs.getBigDecimal("IMPORTE")));
    }

    public List<ProductoStockBajo> stockBajo(long idEmpleado) {
        return consulta("{call pkg_reporte.stock_bajo(?, ?)}", idEmpleado, null, null, null,
                rs -> new ProductoStockBajo(rs.getString("CODIGO"), rs.getString("NOMBRE"), rs.getString("UNIDAD_MEDIDA"),
                        rs.getBigDecimal("STOCK_ACTUAL"), rs.getBigDecimal("STOCK_MINIMO")));
    }
}
