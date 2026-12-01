package kevin.web.repositorio;

import java.sql.CallableStatement;
import java.sql.Types;

import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import kevin.web.seguridad.UsuarioSistema;

@Repository
public class SeguridadRepositorio {

    private final JdbcTemplate jdbc;

    public SeguridadRepositorio(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Llama a PKG_SEGURIDAD.LOGIN. Oracle lanza ORA-20010 si las credenciales no son validas. */
    public UsuarioSistema login(String usuario, String clave) {
        return jdbc.execute((ConnectionCallback<UsuarioSistema>) cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_seguridad.login(?, ?, ?, ?, ?)}")) {
                cs.setString(1, usuario);
                cs.setString(2, clave);
                cs.registerOutParameter(3, Types.NUMERIC);
                cs.registerOutParameter(4, Types.VARCHAR);
                cs.registerOutParameter(5, Types.VARCHAR);
                cs.execute();
                return new UsuarioSistema(cs.getLong(3), usuario, cs.getString(4), cs.getString(5));
            }
        });
    }
}
