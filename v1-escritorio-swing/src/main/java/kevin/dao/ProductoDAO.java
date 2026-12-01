package kevin.dao;

import java.math.BigDecimal;
import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;
import java.util.ArrayList;
import java.util.List;

import kevin.modelo.Producto;
import kevin.util.Conexion;
import kevin.util.Sesion;

public final class ProductoDAO {

    private ProductoDAO() { }

    private static long empleado() {
        return Sesion.actual().id();
    }

    private static Producto mapear(ResultSet rs) throws SQLException {
        return new Producto(
                rs.getLong("ID_PRODUCTO"),
                rs.getString("CODIGO"),
                rs.getString("NOMBRE"),
                rs.getLong("ID_CATEGORIA"),
                rs.getString("CATEGORIA"),
                rs.getString("UNIDAD_MEDIDA"),
                rs.getBigDecimal("PRECIO_VENTA"),
                rs.getBigDecimal("STOCK_ACTUAL"),
                rs.getBigDecimal("STOCK_MINIMO"),
                "S".equals(rs.getString("BAJO_STOCK")),
                rs.getString("ESTADO"));
    }

    /** idCategoria = null para no filtrar por categoria. */
    public static List<Producto> listar(String texto, Long idCategoria, boolean soloActivos) throws SQLException {
        return Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_producto.listar(?, ?, ?, ?)}")) {
                cs.setString(1, texto);
                if (idCategoria == null) {
                    cs.setNull(2, Types.NUMERIC);
                } else {
                    cs.setLong(2, idCategoria);
                }
                cs.setString(3, soloActivos ? "S" : "N");
                cs.registerOutParameter(4, Types.REF_CURSOR);
                cs.execute();

                List<Producto> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(4)) {
                    while (rs.next()) {
                        lista.add(mapear(rs));
                    }
                }
                return lista;
            }
        });
    }

    /** Crea el producto con stock 0 y devuelve su id. */
    public static long insertar(String codigo, String nombre, long idCategoria, String unidad,
                                BigDecimal precio, BigDecimal stockMinimo) throws SQLException {
        return Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_producto.insertar(?, ?, ?, ?, ?, ?, ?, ?)}")) {
                cs.setLong(1, empleado());
                cs.setString(2, codigo);
                cs.setString(3, nombre);
                cs.setLong(4, idCategoria);
                cs.setString(5, unidad);
                cs.setBigDecimal(6, precio);
                cs.setBigDecimal(7, stockMinimo);
                cs.registerOutParameter(8, Types.NUMERIC);
                cs.execute();
                return cs.getLong(8);
            }
        });
    }

    public static void actualizar(long id, String nombre, long idCategoria,
                                  BigDecimal precio, BigDecimal stockMinimo) throws SQLException {
        Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_producto.actualizar(?, ?, ?, ?, ?, ?)}")) {
                cs.setLong(1, empleado());
                cs.setLong(2, id);
                cs.setString(3, nombre);
                cs.setLong(4, idCategoria);
                cs.setBigDecimal(5, precio);
                cs.setBigDecimal(6, stockMinimo);
                cs.execute();
                return null;
            }
        });
    }

    /** estado: "A" (activar) o "I" (desactivar). */
    public static void cambiarEstado(long id, String estado) throws SQLException {
        Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_producto.cambiar_estado(?, ?, ?)}")) {
                cs.setLong(1, empleado());
                cs.setLong(2, id);
                cs.setString(3, estado);
                cs.execute();
                return null;
            }
        });
    }

    public static void registrarIngreso(long id, BigDecimal cantidad, String observacion) throws SQLException {
        Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_producto.registrar_ingreso(?, ?, ?, ?)}")) {
                cs.setLong(1, empleado());
                cs.setLong(2, id);
                cs.setBigDecimal(3, cantidad);
                cs.setString(4, observacion);
                cs.execute();
                return null;
            }
        });
    }
}
