package kevin.dao;

import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;

import kevin.modelo.Cliente;
import kevin.util.Conexion;
import kevin.util.Sesion;

public final class ClienteDAO {

    private ClienteDAO() { }

    private static Cliente mapear(ResultSet rs) throws SQLException {
        return new Cliente(
                rs.getLong("ID_CLIENTE"),
                rs.getString("TIPO_DOCUMENTO"),
                rs.getString("NUMERO_DOCUMENTO"),
                rs.getString("NOMBRE_RAZON_SOCIAL"),
                rs.getString("TELEFONO"),
                rs.getString("DIRECCION"),
                rs.getString("ESTADO"));
    }

    /** tipoDocumento = null para listar todos los tipos. */
    public static List<Cliente> listar(String texto, String tipoDocumento, boolean soloActivos) throws SQLException {
        return Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_cliente.listar(?, ?, ?, ?)}")) {
                cs.setString(1, texto);
                cs.setString(2, tipoDocumento);
                cs.setString(3, soloActivos ? "S" : "N");
                cs.registerOutParameter(4, Types.REF_CURSOR);
                cs.execute();

                List<Cliente> lista = new ArrayList<>();
                try (ResultSet rs = (ResultSet) cs.getObject(4)) {
                    while (rs.next()) {
                        lista.add(mapear(rs));
                    }
                }
                return lista;
            }
        });
    }

    /** Busqueda exacta por documento (se usara en la pantalla de ventas). */
    public static Optional<Cliente> porDocumento(String tipoDocumento, String numero) throws SQLException {
        return Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_cliente.obtener_por_documento(?, ?, ?)}")) {
                cs.setString(1, tipoDocumento);
                cs.setString(2, numero);
                cs.registerOutParameter(3, Types.REF_CURSOR);
                cs.execute();

                try (ResultSet rs = (ResultSet) cs.getObject(3)) {
                    return rs.next() ? Optional.of(mapear(rs)) : Optional.<Cliente>empty();
                }
            }
        });
    }

    public static long insertar(String tipoDocumento, String numero, String nombre,
                                String telefono, String direccion) throws SQLException {
        return Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_cliente.insertar(?, ?, ?, ?, ?, ?, ?)}")) {
                cs.setLong(1, Sesion.actual().id());
                cs.setString(2, tipoDocumento);
                cs.setString(3, numero);
                cs.setString(4, nombre);
                cs.setString(5, telefono);
                cs.setString(6, direccion);
                cs.registerOutParameter(7, Types.NUMERIC);
                cs.execute();
                return cs.getLong(7);
            }
        });
    }

    public static void actualizar(long id, String nombre, String telefono, String direccion) throws SQLException {
        Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_cliente.actualizar(?, ?, ?, ?, ?)}")) {
                cs.setLong(1, Sesion.actual().id());
                cs.setLong(2, id);
                cs.setString(3, nombre);
                cs.setString(4, telefono);
                cs.setString(5, direccion);
                cs.execute();
                return null;
            }
        });
    }

    /** estado: "A" (activar) o "I" (desactivar). Solo ADMIN. */
    public static void cambiarEstado(long id, String estado) throws SQLException {
        Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_cliente.cambiar_estado(?, ?, ?)}")) {
                cs.setLong(1, Sesion.actual().id());
                cs.setLong(2, id);
                cs.setString(3, estado);
                cs.execute();
                return null;
            }
        });
    }
}
