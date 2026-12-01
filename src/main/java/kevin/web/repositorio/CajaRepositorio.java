package kevin.web.repositorio;

import java.math.BigDecimal;
import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.sql.Types;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import kevin.web.modelo.CajaAbierta;
import kevin.web.modelo.CajaActual;
import kevin.web.modelo.CajaCierre;
import kevin.web.modelo.RetiroDia;

/** Acceso al paquete PKG_CAJA: abrir, cerrar y consultar cajas. */
@Repository
public class CajaRepositorio {

    private final JdbcTemplate jdbc;

    public CajaRepositorio(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    private static LocalDateTime fecha(ResultSet rs, String columna) throws SQLException {
        Timestamp t = rs.getTimestamp(columna);
        return t == null ? null : t.toLocalDateTime();
    }

    private static CajaCierre mapear(ResultSet rs) throws SQLException {
        int ventas = rs.getInt("NUM_VENTAS");
        Integer numVentas = rs.wasNull() ? null : ventas;
        return new CajaCierre(
                rs.getLong("ID_CAJA"),
                fecha(rs, "FECHA_APERTURA"),
                fecha(rs, "FECHA_CIERRE"),
                rs.getBigDecimal("MONTO_INICIAL"),
                numVentas,
                rs.getBigDecimal("TOTAL_EFECTIVO"),
                rs.getBigDecimal("TOTAL_TARJETA"),
                rs.getBigDecimal("TOTAL_YAPE_PLIN"),
                rs.getBigDecimal("TOTAL_TRANSFERENCIA"),
                rs.getBigDecimal("EFECTIVO_ESPERADO"),
                rs.getBigDecimal("EFECTIVO_CONTADO"),
                rs.getBigDecimal("DIFERENCIA"),
                rs.getString("OBSERVACION"),
                rs.getString("ESTADO"),
                rs.getString("CAJERO"),
                rs.getString("PUNTO_VENTA"));
    }

    /** Abre la caja del punto de venta. El monto de apertura lo decide Oracle. */
    @Transactional
    public long abrir(long idEmpleado, long idPuntoVenta) {
        return jdbc.execute((ConnectionCallback<Long>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_caja.abrir(?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, idPuntoVenta);
                cs.registerOutParameter(3, Types.NUMERIC);
                cs.execute();
                return cs.getLong(3);
            }
        });
    }

    /** Monto con que se abriria hoy la caja de ese punto de venta. */
    public BigDecimal proximaApertura(long idPuntoVenta) {
        return jdbc.execute((ConnectionCallback<BigDecimal>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_caja.proxima_apertura(?, ?)}")) {
                cs.setLong(1, idPuntoVenta);
                cs.registerOutParameter(2, Types.NUMERIC);
                cs.execute();
                return cs.getBigDecimal(2);
            }
        });
    }

    /** La caja abierta del punto de venta (de quien sea), con totales en vivo; vacio si esta cerrada. */
    public Optional<CajaActual> actual(long idEmpleado, long idPuntoVenta) {
        return jdbc.execute((ConnectionCallback<Optional<CajaActual>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_caja.actual(?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, idPuntoVenta);
                cs.registerOutParameter(3, Types.REF_CURSOR);
                cs.execute();
                try (ResultSet rs = (ResultSet) cs.getObject(3)) {
                    if (!rs.next()) {
                        return Optional.<CajaActual>empty();
                    }
                    return Optional.of(new CajaActual(
                            rs.getLong("ID_CAJA"),
                            rs.getLong("ID_EMPLEADO"),
                            rs.getString("CAJERO"),
                            "S".equals(rs.getString("ES_MIA")),
                            rs.getString("PUNTO_VENTA"),
                            fecha(rs, "FECHA_APERTURA"),
                            rs.getBigDecimal("MONTO_INICIAL"),
                            rs.getInt("NUM_VENTAS"),
                            rs.getBigDecimal("TOTAL_EFECTIVO"),
                            rs.getBigDecimal("TOTAL_TARJETA"),
                            rs.getBigDecimal("TOTAL_YAPE_PLIN"),
                            rs.getBigDecimal("TOTAL_TRANSFERENCIA"),
                            rs.getBigDecimal("EFECTIVO_ESPERADO"),
                            rs.getBigDecimal("TOTAL_VENTAS")));
                }
            }
        });
    }

    /** Caja abierta del empleado en ese punto de venta (o en cualquiera si idPuntoVenta es null). */
    public Optional<CajaAbierta> abiertaDe(long idEmpleado, Long idPuntoVenta) {
        return jdbc.execute((ConnectionCallback<Optional<CajaAbierta>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_caja.abierta_de(?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                if (idPuntoVenta == null) {
                    cs.setNull(2, Types.NUMERIC);
                } else {
                    cs.setLong(2, idPuntoVenta);
                }
                cs.registerOutParameter(3, Types.NUMERIC);
                cs.registerOutParameter(4, Types.VARCHAR);
                cs.execute();
                long id = cs.getLong(3);
                if (cs.wasNull()) {
                    return Optional.<CajaAbierta>empty();
                }
                return Optional.of(new CajaAbierta(id, cs.getString(4)));
            }
        });
    }

    /** Cierra la caja abierta del empleado y devuelve el id de la caja cerrada. */
    @Transactional
    public long cerrar(long idEmpleado, BigDecimal efectivoContado, String observacion) {
        return jdbc.execute((ConnectionCallback<Long>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_caja.cerrar(?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setBigDecimal(2, efectivoContado);
                cs.setString(3, observacion);
                cs.registerOutParameter(4, Types.NUMERIC);
                cs.execute();
                return cs.getLong(4);
            }
        });
    }

    public Optional<CajaCierre> obtener(long idEmpleado, long id) {
        return jdbc.execute((ConnectionCallback<Optional<CajaCierre>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_caja.obtener(?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, id);
                cs.registerOutParameter(3, Types.REF_CURSOR);
                cs.execute();
                try (ResultSet rs = (ResultSet) cs.getObject(3)) {
                    return rs.next() ? Optional.of(mapear(rs)) : Optional.<CajaCierre>empty();
                }
            }
        });
    }

    public List<CajaCierre> listar(long idEmpleado, LocalDate desde, LocalDate hasta) {
        return jdbc.execute((ConnectionCallback<List<CajaCierre>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_caja.listar(?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setDate(2, desde == null ? null : java.sql.Date.valueOf(desde));
                cs.setDate(3, hasta == null ? null : java.sql.Date.valueOf(hasta));
                cs.registerOutParameter(4, Types.REF_CURSOR);
                cs.execute();
                List<CajaCierre> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(4)) {
                    while (rs.next()) {
                        lista.add(mapear(rs));
                    }
                }
                return lista;
            }
        });
    }

    /** Solo administrador: cierra una caja que quedo abierta. */
    @Transactional
    public long cerrarForzado(long idAdmin, long idCaja, BigDecimal efectivoContado, String observacion) {
        return jdbc.execute((ConnectionCallback<Long>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_caja.cerrar_forzado(?, ?, ?, ?, ?)}")) {
                cs.setLong(1, idAdmin);
                cs.setLong(2, idCaja);
                cs.setBigDecimal(3, efectivoContado);
                cs.setString(4, observacion);
                cs.registerOutParameter(5, Types.NUMERIC);
                cs.execute();
                return cs.getLong(5);
            }
        });
    }

    /** Retiros del barrido diario (solo administrador). */
    public List<RetiroDia> retiros(long idAdmin, LocalDate desde, LocalDate hasta) {
        return jdbc.execute((ConnectionCallback<List<RetiroDia>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_caja.listar_retiros(?, ?, ?, ?)}")) {
                cs.setLong(1, idAdmin);
                cs.setDate(2, desde == null ? null : java.sql.Date.valueOf(desde));
                cs.setDate(3, hasta == null ? null : java.sql.Date.valueOf(hasta));
                cs.registerOutParameter(4, Types.REF_CURSOR);
                cs.execute();
                List<RetiroDia> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(4)) {
                    while (rs.next()) {
                        lista.add(new RetiroDia(
                                rs.getLong("ID_CIERRE_DIA"),
                                fecha(rs, "FECHA_PROCESO"),
                                rs.getString("PUNTO_VENTA"),
                                rs.getBigDecimal("SALDO_ANTES"),
                                rs.getBigDecimal("RETIRO"),
                                rs.getBigDecimal("REPOSICION"),
                                rs.getBigDecimal("FONDO_DEJADO"),
                                rs.getString("ORIGEN")));
                    }
                }
                return lista;
            }
        });
    }
}
