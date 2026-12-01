package kevin.dao;

import java.math.BigDecimal;
import java.sql.CallableStatement;
import java.sql.Clob;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

import kevin.modelo.ItemVenta;
import kevin.modelo.ResultadoVenta;
import kevin.modelo.VentaResumen;
import kevin.util.Conexion;
import kevin.util.Sesion;

public final class VentaDAO {

    private VentaDAO() { }

    /**
     * Registra una venta completa en UNA transaccion: crea la cabecera, agrega cada producto
     * (Oracle valida y descuenta el stock) y finaliza (pago + comprobante).
     * Si cualquier paso falla se hace ROLLBACK y no queda nada guardado.
     *
     * @param montoRecibido solo se usa con pago EFECTIVO (puede ser null en los demas medios)
     */
    public static ResultadoVenta registrar(long idCliente, String tipoComprobante, String medioPago,
                                           BigDecimal montoRecibido, List<ItemVenta> items) throws SQLException {
        return Conexion.transaccion(cn -> {
            long empleado = Sesion.actual().id();
            long idVenta;

            try (CallableStatement cs = cn.prepareCall("{call pkg_venta.crear(?, ?, ?)}")) {
                cs.setLong(1, empleado);
                cs.setLong(2, idCliente);
                cs.registerOutParameter(3, Types.NUMERIC);
                cs.execute();
                idVenta = cs.getLong(3);
            }

            try (CallableStatement cs = cn.prepareCall("{call pkg_venta.agregar_item(?, ?, ?, ?)}")) {
                for (ItemVenta item : items) {
                    cs.setLong(1, empleado);
                    cs.setLong(2, idVenta);
                    cs.setLong(3, item.idProducto());
                    cs.setBigDecimal(4, item.cantidad());
                    cs.execute();
                }
            }

            try (CallableStatement cs = cn.prepareCall("{call pkg_venta.finalizar(?, ?, ?, ?, ?, ?, ?, ?)}")) {
                cs.setLong(1, empleado);
                cs.setLong(2, idVenta);
                cs.setString(3, tipoComprobante);
                cs.setString(4, medioPago);
                if (montoRecibido == null) {
                    cs.setNull(5, Types.NUMERIC);
                } else {
                    cs.setBigDecimal(5, montoRecibido);
                }
                cs.registerOutParameter(6, Types.VARCHAR);
                cs.registerOutParameter(7, Types.NUMERIC);
                cs.registerOutParameter(8, Types.NUMERIC);
                cs.execute();
                return new ResultadoVenta(idVenta, cs.getString(6), cs.getLong(7), cs.getBigDecimal(8));
            }
        });
    }

    /** Solo ADMIN. Devuelve el stock y marca la venta como anulada. */
    public static void anular(long idVenta, String motivo) throws SQLException {
        Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_venta.anular(?, ?, ?)}")) {
                cs.setLong(1, Sesion.actual().id());
                cs.setLong(2, idVenta);
                cs.setString(3, motivo);
                cs.execute();
                return null;
            }
        });
    }

    /** estado: "EMITIDA", "ANULADA" o null para todas. El vendedor solo recibe sus ventas. */
    public static List<VentaResumen> listar(LocalDate desde, LocalDate hasta, String estado) throws SQLException {
        return Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_venta.listar(?, ?, ?, ?, ?)}")) {
                cs.setLong(1, Sesion.actual().id());
                cs.setDate(2, java.sql.Date.valueOf(desde));
                cs.setDate(3, java.sql.Date.valueOf(hasta));
                cs.setString(4, estado);
                cs.registerOutParameter(5, Types.REF_CURSOR);
                cs.execute();

                List<VentaResumen> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(5)) {
                    while (rs.next()) {
                        lista.add(new VentaResumen(
                                rs.getLong("ID_VENTA"),
                                rs.getTimestamp("FECHA_VENTA").toLocalDateTime(),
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

    /**
     * Texto del comprobante (ticket). Lo arma Oracle con PKG_VENTA.TICKET;
     * la aplicacion solo lo muestra. Un vendedor solo puede pedir tickets de sus ventas.
     */
    public static String ticket(long idVenta) throws SQLException {
        return Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_venta.ticket(?, ?, ?)}")) {
                cs.setLong(1, Sesion.actual().id());
                cs.setLong(2, idVenta);
                cs.registerOutParameter(3, Types.CLOB);
                cs.execute();

                Clob clob = cs.getClob(3);
                if (clob == null) {
                    return "";
                }
                try {
                    return clob.getSubString(1, (int) clob.length());
                } finally {
                    clob.free();
                }
            }
        });
    }
}
