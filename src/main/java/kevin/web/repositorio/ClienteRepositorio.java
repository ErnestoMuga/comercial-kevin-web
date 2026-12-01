package kevin.web.repositorio;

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

import kevin.web.modelo.Cliente;

/** Acceso al paquete PKG_CLIENTE. */
@Repository
public class ClienteRepositorio {

    private final JdbcTemplate jdbc;

    public ClienteRepositorio(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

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

    /** tipo = null para todos los tipos de documento. */
    public List<Cliente> listar(String texto, String tipo, boolean soloActivos) {
        return jdbc.execute((ConnectionCallback<List<Cliente>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_cliente.listar(?, ?, ?, ?)}")) {
                cs.setString(1, texto);
                cs.setString(2, tipo);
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

    /** Busqueda exacta por documento (tambien se usara en la pantalla de ventas). */
    public Optional<Cliente> porDocumento(String tipo, String numero) {
        return jdbc.execute((ConnectionCallback<Optional<Cliente>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_cliente.obtener_por_documento(?, ?, ?)}")) {
                cs.setString(1, tipo);
                cs.setString(2, numero);
                cs.registerOutParameter(3, Types.REF_CURSOR);
                cs.execute();

                try (ResultSet rs = (ResultSet) cs.getObject(3)) {
                    return rs.next() ? Optional.of(mapear(rs)) : Optional.<Cliente>empty();
                }
            }
        });
    }

    @Transactional
    public long insertar(long idEmpleado, String tipo, String numero, String nombre,
                         String telefono, String direccion) {
        return jdbc.execute((ConnectionCallback<Long>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_cliente.insertar(?, ?, ?, ?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setString(2, tipo);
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

    @Transactional
    public void actualizar(long idEmpleado, long id, String nombre, String telefono, String direccion) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_cliente.actualizar(?, ?, ?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, id);
                cs.setString(3, nombre);
                cs.setString(4, telefono);
                cs.setString(5, direccion);
                cs.execute();
                return null;
            }
        });
    }

    /** Solo ADMIN. estado: "A" (activar) o "I" (desactivar). */
    @Transactional
    public void cambiarEstado(long idEmpleado, long id, String estado) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_cliente.cambiar_estado(?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, id);
                cs.setString(3, estado);
                cs.execute();
                return null;
            }
        });
    }
}
