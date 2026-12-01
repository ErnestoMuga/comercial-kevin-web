package kevin.web.repositorio;

import java.math.BigDecimal;
import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import kevin.web.modelo.Producto;

/**
 * Acceso al paquete PKG_PRODUCTO. Toda la logica (validaciones, permisos, stock)
 * esta en Oracle: aqui solo se llama a los procedimientos.
 */
@Repository
public class ProductoRepositorio {

    private final JdbcTemplate jdbc;

    public ProductoRepositorio(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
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

    /** texto e idCategoria pueden ser null (sin filtro). */
    public List<Producto> listar(String texto, Long idCategoria, boolean soloActivos) {
        return jdbc.execute((ConnectionCallback<List<Producto>>) cn -> {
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

    public Optional<Producto> obtener(long id) {
        return jdbc.execute((ConnectionCallback<Optional<Producto>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_producto.obtener(?, ?)}")) {
                cs.setLong(1, id);
                cs.registerOutParameter(2, Types.REF_CURSOR);
                cs.execute();

                try (ResultSet rs = (ResultSet) cs.getObject(2)) {
                    return rs.next() ? Optional.of(mapear(rs)) : Optional.<Producto>empty();
                }
            }
        });
    }

    /** Crea el producto con stock 0 y devuelve su id. */
    @Transactional
    public long insertar(long idEmpleado, String codigo, String nombre, long idCategoria, String unidad,
                         BigDecimal precio, BigDecimal stockMinimo) {
        return jdbc.execute((ConnectionCallback<Long>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_producto.insertar(?, ?, ?, ?, ?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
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

    @Transactional
    public void actualizar(long idEmpleado, long id, String nombre, long idCategoria,
                           BigDecimal precio, BigDecimal stockMinimo) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_producto.actualizar(?, ?, ?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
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
    @Transactional
    public void cambiarEstado(long idEmpleado, long id, String estado) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_producto.cambiar_estado(?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, id);
                cs.setString(3, estado);
                cs.execute();
                return null;
            }
        });
    }

    @Transactional
    public void registrarIngreso(long idEmpleado, long id, BigDecimal cantidad, String observacion) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_producto.registrar_ingreso(?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, id);
                cs.setBigDecimal(3, cantidad);
                cs.setString(4, observacion);
                cs.execute();
                return null;
            }
        });
    }
}
