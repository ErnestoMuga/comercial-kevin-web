package kevin.dao;

import java.sql.CallableStatement;
import java.sql.SQLException;
import java.sql.Types;

import kevin.modelo.Empleado;
import kevin.util.Conexion;

public final class SeguridadDAO {

    private SeguridadDAO() { }

    /** Llama a PKG_SEGURIDAD.LOGIN. Lanza SQLException (ORA-20010) si las credenciales no son validas. */
    public static Empleado login(String usuario, String clave) throws SQLException {
        return Conexion.transaccion(cn -> {
            try (CallableStatement cs = cn.prepareCall("{call pkg_seguridad.login(?, ?, ?, ?, ?)}")) {
                cs.setString(1, usuario);
                cs.setString(2, clave);
                cs.registerOutParameter(3, Types.NUMERIC);
                cs.registerOutParameter(4, Types.VARCHAR);
                cs.registerOutParameter(5, Types.VARCHAR);
                cs.execute();
                return new Empleado(cs.getLong(3), cs.getString(4), cs.getString(5));
            }
        });
    }
}
