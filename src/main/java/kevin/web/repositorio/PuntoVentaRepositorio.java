package kevin.web.repositorio;

import java.math.BigDecimal;
import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.Timestamp;
import java.sql.Types;
import java.util.ArrayList;
import java.util.List;

import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import kevin.web.modelo.PuntoVenta;

/** Acceso al paquete PKG_PUNTO_VENTA. */
@Repository
public class PuntoVentaRepositorio {

    private final JdbcTemplate jdbc;

    public PuntoVentaRepositorio(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Puntos de venta activos. Se usa antes de iniciar sesion. */
    public List<PuntoVenta> activos() {
        return jdbc.execute((ConnectionCallback<List<PuntoVenta>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_punto_venta.listar_activos(?)}")) {
                cs.registerOutParameter(1, Types.REF_CURSOR);
                cs.execute();
                List<PuntoVenta> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(1)) {
                    while (rs.next()) {
                        lista.add(new PuntoVenta(rs.getLong("ID_PUNTO_VENTA"), rs.getString("NOMBRE"), "A",
                                null, null, null));
                    }
                }
                return lista;
            }
        });
    }

    /** Todos los puntos de venta con su caja abierta (solo administrador). */
    public List<PuntoVenta> todos(long idAdmin) {
        return jdbc.execute((ConnectionCallback<List<PuntoVenta>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_punto_venta.listar(?, ?)}")) {
                cs.setLong(1, idAdmin);
                cs.registerOutParameter(2, Types.REF_CURSOR);
                cs.execute();
                List<PuntoVenta> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(2)) {
                    while (rs.next()) {
                        long idCaja = rs.getLong("ID_CAJA_ABIERTA");
                        Long caja = rs.wasNull() ? null : idCaja;
                        Timestamp t = rs.getTimestamp("FECHA_APERTURA");
                        lista.add(new PuntoVenta(rs.getLong("ID_PUNTO_VENTA"), rs.getString("NOMBRE"),
                                rs.getString("ESTADO"), caja, rs.getString("CAJERO"),
                                t == null ? null : t.toLocalDateTime()));
                    }
                }
                return lista;
            }
        });
    }

    @Transactional
    public void fijarCantidad(long idAdmin, int cantidad) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_punto_venta.fijar_cantidad(?, ?)}")) {
                cs.setLong(1, idAdmin);
                cs.setInt(2, cantidad);
                cs.execute();
                return null;
            }
        });
    }

    @Transactional
    public void renombrar(long idAdmin, long id, String nombre) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_punto_venta.renombrar(?, ?, ?)}")) {
                cs.setLong(1, idAdmin);
                cs.setLong(2, id);
                cs.setString(3, nombre);
                cs.execute();
                return null;
            }
        });
    }

    public BigDecimal fondo() {
        return jdbc.execute((ConnectionCallback<BigDecimal>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_punto_venta.obtener_fondo(?)}")) {
                cs.registerOutParameter(1, Types.NUMERIC);
                cs.execute();
                return cs.getBigDecimal(1);
            }
        });
    }

    @Transactional
    public void fijarFondo(long idAdmin, BigDecimal monto) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_punto_venta.fijar_fondo(?, ?)}")) {
                cs.setLong(1, idAdmin);
                cs.setBigDecimal(2, monto);
                cs.execute();
                return null;
            }
        });
    }
}
