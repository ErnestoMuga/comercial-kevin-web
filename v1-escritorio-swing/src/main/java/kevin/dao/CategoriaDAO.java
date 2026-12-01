package kevin.dao;

import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;
import java.util.ArrayList;
import java.util.List;

import kevin.modelo.Categoria;
import kevin.util.Conexion;
import kevin.util.Sesion;

public final class CategoriaDAO {

    private CategoriaDAO() { }

    public static List<Categoria> listar(String texto, boolean soloActivos) throws SQLException {
        return Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_categoria.listar(?, ?, ?)}")) {
                cs.setString(1, texto);
                cs.setString(2, soloActivos ? "S" : "N");
                cs.registerOutParameter(3, Types.REF_CURSOR);
                cs.execute();

                List<Categoria> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(3)) {
                    while (rs.next()) {
                        lista.add(new Categoria(
                                rs.getLong("ID_CATEGORIA"),
                                rs.getString("NOMBRE"),
                                rs.getString("ESTADO"),
                                rs.getInt("PRODUCTOS_ACTIVOS")));
                    }
                }
                return lista;
            }
        });
    }

    public static long insertar(String nombre) throws SQLException {
        return Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_categoria.insertar(?, ?, ?)}")) {
                cs.setLong(1, Sesion.actual().id());
                cs.setString(2, nombre);
                cs.registerOutParameter(3, Types.NUMERIC);
                cs.execute();
                return cs.getLong(3);
            }
        });
    }

    public static void actualizar(long id, String nombre) throws SQLException {
        Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_categoria.actualizar(?, ?, ?)}")) {
                cs.setLong(1, Sesion.actual().id());
                cs.setLong(2, id);
                cs.setString(3, nombre);
                cs.execute();
                return null;
            }
        });
    }

    /** estado: "A" (activar) o "I" (desactivar). */
    public static void cambiarEstado(long id, String estado) throws SQLException {
        Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_categoria.cambiar_estado(?, ?, ?)}")) {
                cs.setLong(1, Sesion.actual().id());
                cs.setLong(2, id);
                cs.setString(3, estado);
                cs.execute();
                return null;
            }
        });
    }
}
