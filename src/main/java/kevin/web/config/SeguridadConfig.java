package kevin.web.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.authentication.AuthenticationServiceException;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.logout.SecurityContextLogoutHandler;

import java.util.List;

import kevin.web.modelo.PuntoVenta;
import kevin.web.repositorio.PuntoVentaRepositorio;
import kevin.web.seguridad.PuntoVentaSesion;
import kevin.web.seguridad.SesionInfo;

@Configuration
@EnableWebSecurity
public class SeguridadConfig {

    @Bean
    public SecurityFilterChain filtros(HttpSecurity http, PuntoVentaRepositorio puntos) throws Exception {
        http
            // El visor de reportes muestra el PDF dentro de un iframe de la misma pagina
            .headers(cabeceras -> cabeceras.frameOptions(marco -> marco.sameOrigin()))
            .authorizeHttpRequests(auth -> auth
                // Recursos publicos: login, estilos, scripts, imagenes y la pagina de error
                .requestMatchers("/login", "/css/**", "/js/**", "/vendor/**", "/error").permitAll()
                // Solo el administrador crea, edita o cambia el catalogo
                .requestMatchers(HttpMethod.POST, "/productos/**").hasRole("ADMIN")
                .requestMatchers("/productos/nuevo", "/productos/*/editar").hasRole("ADMIN")
                // Categorias y empleados: solo administrador
                .requestMatchers("/categorias/**", "/empleados/**", "/auditoria/**", "/reportes/**",
                        "/puntos-venta/**").hasRole("ADMIN")
                // Anular una venta: solo administrador
                .requestMatchers(HttpMethod.POST, "/ventas/*/anular").hasRole("ADMIN")
                // Clientes: el vendedor puede registrar y editar, pero no activar ni desactivar
                .requestMatchers(HttpMethod.POST, "/clientes/*/estado").hasRole("ADMIN")
                .anyRequest().authenticated())
            .formLogin(form -> form
                .loginPage("/login")
                .loginProcessingUrl("/login")
                // Al entrar se guarda el punto de venta elegido (si hay uno solo, ese mismo)
                .successHandler((request, response, autenticacion) -> {
                    List<PuntoVenta> activos = puntos.activos();
                    PuntoVenta elegido = null;
                    if (activos.size() == 1) {
                        elegido = activos.get(0);
                    } else {
                        String parametro = request.getParameter("puntoVenta");
                        for (PuntoVenta p : activos) {
                            if (String.valueOf(p.id()).equals(parametro)) {
                                elegido = p;
                            }
                        }
                    }
                    if (elegido == null) {
                        new SecurityContextLogoutHandler().logout(request, response, autenticacion);
                        request.getSession().setAttribute("loginError", "Elige el punto de venta donde vas a trabajar.");
                        response.sendRedirect(request.getContextPath() + "/login?error");
                        return;
                    }
                    request.getSession().setAttribute(PuntoVentaSesion.ATRIBUTO,
                            new PuntoVentaSesion(elegido.id(), elegido.nombre()));
                    request.getSession().setAttribute(SesionInfo.ATRIBUTO, System.currentTimeMillis());
                    response.sendRedirect(request.getContextPath() + "/ventas/nueva");
                })
                .failureHandler((request, response, excepcion) -> {
                    String mensaje = (excepcion instanceof BadCredentialsException
                            || excepcion instanceof AuthenticationServiceException)
                            ? excepcion.getMessage()
                            : "No se pudo iniciar sesión.";
                    request.getSession().setAttribute("loginError", mensaje);
                    response.sendRedirect(request.getContextPath() + "/login?error");
                })
                .permitAll())
            // El cierre de sesion lo hace POST /salir (LoginController): exige la caja cerrada
            .logout(salida -> salida.disable());
        // CSRF queda activado (valor por defecto): los formularios Thymeleaf incluyen el token solos.
        return http.build();
    }
}
