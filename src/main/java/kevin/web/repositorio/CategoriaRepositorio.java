package kevin.web.repositorio;

import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.Types;
import java.util.ArrayList;
import java.util.List;

import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import kevin.web.modelo.Categoria;

/** Acceso al paquete PKG_CATEGORIA. */
@Repository
public class CategoriaRepositorio {

    private final JdbcTemplate jdbc;

    public CategoriaRepositorio(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<Categoria> listar(boolean soloActivas) {
        return listar(null, soloActivas);
    }

    public List<Categoria> listar(String texto, boolean soloActivas) {
        return jdbc.execute((ConnectionCallback<List<Categoria>>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_categoria.listar(?, ?, ?)}")) {
                cs.setString(1, texto);
                cs.setString(2, soloActivas ? "S" : "N");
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

    @Transactional
    public long insertar(long idEmpleado, String nombre) {
        return jdbc.execute((ConnectionCallback<Long>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_categoria.insertar(?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setString(2, nombre);
                cs.registerOutParameter(3, Types.NUMERIC);
                cs.execute();
                return cs.getLong(3);
            }
        });
    }

    @Transactional
    public void actualizar(long idEmpleado, long id, String nombre) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_categoria.actualizar(?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, id);
                cs.setString(3, nombre);
                cs.execute();
                return null;
            }
        });
    }

    /** estado: "A" (activar) o "I" (desactivar). Oracle no deja desactivar una categoria con productos activos. */
    @Transactional
    public void cambiarEstado(long idEmpleado, long id, String estado) {
        jdbc.execute((ConnectionCallback<Void>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_categoria.cambiar_estado(?, ?, ?)}")) {
                cs.setLong(1, idEmpleado);
                cs.setLong(2, id);
                cs.setString(3, estado);
                cs.execute();
                return null;
            }
        });
    }
}
