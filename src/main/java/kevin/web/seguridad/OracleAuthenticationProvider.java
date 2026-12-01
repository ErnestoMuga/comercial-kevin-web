package kevin.web.seguridad;

import java.util.List;
import java.util.Locale;

import org.springframework.dao.DataAccessException;
import org.springframework.security.authentication.AuthenticationProvider;
import org.springframework.security.authentication.AuthenticationServiceException;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.AuthenticationException;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.stereotype.Component;

import kevin.web.repositorio.SeguridadRepositorio;
import kevin.web.util.Errores;

/**
 * Valida el usuario y la contrasena llamando a PKG_SEGURIDAD.LOGIN en Oracle.
 * Spring Security solo se encarga de la sesion, los roles y la proteccion CSRF.
 */
@Component
public class OracleAuthenticationProvider implements AuthenticationProvider {

    private static final int ORA_CREDENCIALES_INVALIDAS = 20010;
    private static final int ORA_CUENTA_BLOQUEADA = 20011;

    private final SeguridadRepositorio seguridad;
    private final Errores errores;

    public OracleAuthenticationProvider(SeguridadRepositorio seguridad, Errores errores) {
        this.seguridad = seguridad;
        this.errores = errores;
    }

    @Override
    public Authentication authenticate(Authentication autenticacion) throws AuthenticationException {
        String usuario = autenticacion.getName() == null ? "" : autenticacion.getName().trim().toLowerCase(Locale.ROOT);
        String clave = autenticacion.getCredentials() == null ? "" : autenticacion.getCredentials().toString();

        if (usuario.isEmpty() || clave.isEmpty()) {
            throw new BadCredentialsException("Ingresa tu usuario y contraseña.");
        }

        try {
            UsuarioSistema empleado = seguridad.login(usuario, clave);
            return UsernamePasswordAuthenticationToken.authenticated(empleado, null,
                    List.of(new SimpleGrantedAuthority("ROLE_" + empleado.rol())));
        } catch (DataAccessException e) {
            int codigo = errores.codigo(e);
            if (codigo == ORA_CREDENCIALES_INVALIDAS || codigo == ORA_CUENTA_BLOQUEADA) {
                throw new BadCredentialsException(errores.mensaje(e));
            }
            throw new AuthenticationServiceException(errores.mensaje(e), e);
        }
    }

    @Override
    public boolean supports(Class<?> tipo) {
        return UsernamePasswordAuthenticationToken.class.isAssignableFrom(tipo);
    }
}
