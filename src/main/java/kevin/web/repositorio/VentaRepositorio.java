package kevin.web.repositorio;

import java.math.BigDecimal;
import java.sql.CallableStatement;
import java.sql.Clob;
import java.sql.ResultSet;
import java.sql.Timestamp;
import java.sql.Types;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import kevin.web.api.ItemVentaDto;
import kevin.web.api.VentaRequest;
import kevin.web.api.VentaResultado;
import kevin.web.modelo.LineaVenta;
import kevin.web.modelo.VentaCabecera;
import kevin.web.modelo.VentaResumen;

/**
 * Acceso al paquete PKG_VENTA. Registrar una venta son varias llamadas (crear, agregar_item
 * por producto, finalizar) dentro de UNA sola transaccion: si algo falla, no queda nada guardado.
 */
@Repository
public class VentaRepositorio {

    private final JdbcTemplate jdbc;

    public VentaRepositorio(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @Transactional
    public VentaResultado registrar(long idEmpleado, long idCaja, VentaRequest v) {
        return jdbc.execute((ConnectionCallback<VentaResultado>) cn -> {
            long idVenta;
            try (CallableStatement cs = cn.prepareCall("{call pkg_venta.crear(?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, v.idCliente());
                cs.setLong(3, idCaja);
                cs.registerOutParameter(4, Types.NUMERIC);
                cs.execute();
                idVenta = cs.getLong(4);
            }

            try (CallableStatement cs = cn.prepareCall("{call pkg_venta.agregar_item(?, ?, ?, ?)}")) {
                for (ItemVentaDto item : v.items()) {
                    cs.setLong(1, idEmpleado);
                    cs.setLong(2, idVenta);
                    cs.setLong(3, item.idProducto());
                    cs.setBigDecimal(4, item.cantidad());
                    cs.execute();
                }
            }

            String serie;
            long numero;
            BigDecimal total;
            try (CallableStatement cs = cn.prepareCall("{call pkg_venta.finalizar(?, ?, ?, ?, ?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, idVenta);
                cs.setString(3, v.tipoComprobante());
                cs.setString(4, v.medioPago());
                if (v.montoRecibido() == null) {
                    cs.setNull(5, Types.NUMERIC);
                } else {
                    cs.setBigDecimal(5, v.montoRecibido());
                }
                cs.registerOutParameter(6, Types.VARCHAR);
                cs.registerOutParameter(7, Types.NUMERIC);
                cs.registerOutParameter(8, Types.NUMERIC);
                cs.execute();
                serie = cs.getString(6);
                numero = cs.getLong(7);
                total = cs.getBigDecimal(8);
            }

            return new VentaResultado(idVenta, serie, numero, total, leerTicket(cn, idEmpleado, idVenta));
        });
    }

    private static String leerTicket(java.sql.Connection cn, long idEmpleado, long idVenta) throws java.sql.SQLException {
        try (CallableStatement cs = cn.prepareCall("{call pkg_venta.ticket(?, ?, ?)}")) {
            cs.setLong(1, idEmpleado);
            cs.setLong(2, idVenta);
            cs.registerOutParameter(3, Types.CLOB);
            cs.execute();
            Clob clob = cs.getClob(3);
            return clob == null ? "" : clob.getSubString(1, (int) clob.length());
        }
    }

    /** El ticket lo arma Oracle. Lanza error si un vendedor pide la venta de otro. */
    public String ticket(long idEmpleado, long idVenta) {
        return jdbc.execute((ConnectionCallback<String>) cn -> leerTicket(cn, idEmpleado, idVenta));
    }

    @Transactional
    public void anular(long idEmpleado, long idVenta, String motivo) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_venta.anular(?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, idVenta);
                cs.setString(3, motivo);
                cs.execute();
                return null;
            }
        });
    }

    /** Todos los filtros pueden ser null. El vendedor solo recibe sus propias ventas (lo decide Oracle). */
    public List<VentaResumen> listar(long idEmpleado, LocalDate desde, LocalDate hasta, String estado) {
        return jdbc.execute((ConnectionCallback<List<VentaResumen>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_venta.listar(?, ?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setDate(2, desde == null ? null : java.sql.Date.valueOf(desde));
                cs.setDate(3, hasta == null ? null : java.sql.Date.valueOf(hasta));
                cs.setString(4, estado);
                cs.registerOutParameter(5, Types.REF_CURSOR);
                cs.execute();

                List<VentaResumen> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(5)) {
                    while (rs.next()) {
                        Timestamp f = rs.getTimestamp("FECHA_VENTA");
                        lista.add(new VentaResumen(
                                rs.getLong("ID_VENTA"),
                                f == null ? null : f.toLocalDateTime(),
                                rs.getString("TIPO_COMPROBANTE"),
                                rs.getString("COMPROBANTE"),
                                rs.getString("CLIENTE"),
                                rs.getString("VENDEDOR"),
                                rs.getBigDecimal("TOTAL"),
                                rs.getString("MEDIO_PAGO"),
                                rs.getString("ESTADO")));
                    }
                }
                return lista;
            }
        });
    }

    public Optional<VentaCabecera> cabecera(long idVenta) {
        return jdbc.execute((ConnectionCallback<Optional<VentaCabecera>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_venta.cabecera(?, ?)}")) {
                cs.setLong(1, idVenta);
                cs.registerOutParameter(2, Types.REF_CURSOR);
                cs.execute();
                try (ResultSet rs = (ResultSet) cs.getObject(2)) {
                    if (!rs.next()) {
                        return Optional.<VentaCabecera>empty();
                    }
                    Timestamp f = rs.getTimestamp("FECHA_VENTA");
                    return Optional.of(new VentaCabecera(
                            rs.getLong("ID_VENTA"),
                            f == null ? null : f.toLocalDateTime(),
                            rs.getString("TIPO_COMPROBANTE"),
                            rs.getString("SERIE"),
                            rs.getLong("NUMERO"),
                            rs.getString("TIPO_DOCUMENTO"),
                            rs.getString("NUMERO_DOCUMENTO"),
                            rs.getString("CLIENTE"),
                            rs.getString("DIRECCION"),
                            rs.getString("VENDEDOR"),
                            rs.getBigDecimal("SUBTOTAL"),
                            rs.getBigDecimal("IGV"),
                            rs.getBigDecimal("TOTAL"),
                            rs.getString("MEDIO_PAGO"),
                            rs.getBigDecimal("MONTO_RECIBIDO"),
                            rs.getBigDecimal("VUELTO"),
                            rs.getString("ESTADO"),
                            rs.getString("MOTIVO_ANULACION")));
                }
            }
        });
    }

    public List<LineaVenta> detalle(long idVenta) {
        return jdbc.execute((ConnectionCallback<List<LineaVenta>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_venta.detalle(?, ?)}")) {
                cs.setLong(1, idVenta);
                cs.registerOutParameter(2, Types.REF_CURSOR);
                cs.execute();
                List<LineaVenta> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(2)) {
                    while (rs.next()) {
                        lista.add(new LineaVenta(
                                rs.getString("CODIGO"),
                                rs.getString("NOMBRE"),
                                rs.getString("UNIDAD_MEDIDA"),
                                rs.getBigDecimal("CANTIDAD"),
                                rs.getBigDecimal("PRECIO_UNITARIO"),
                                rs.getBigDecimal("SUBTOTAL")));
                    }
                }
                return lista;
            }
        });
    }
}
