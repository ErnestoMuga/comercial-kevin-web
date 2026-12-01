package kevin.web.controlador;

import java.util.List;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;

import org.springframework.dao.DataAccessException;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.web.authentication.logout.SecurityContextLogoutHandler;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import kevin.web.modelo.CajaAbierta;
import kevin.web.modelo.PuntoVenta;
import kevin.web.repositorio.CajaRepositorio;
import kevin.web.repositorio.PuntoVentaRepositorio;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;

@Controller
public class LoginController {

    private final PuntoVentaRepositorio puntos;
    private final CajaRepositorio cajas;
    private final Errores errores;

    public LoginController(PuntoVentaRepositorio puntos, CajaRepositorio cajas, Errores errores) {
        this.puntos = puntos;
        this.cajas = cajas;
        this.errores = errores;
    }

    @GetMapping("/")
    public String inicio() {
        return "redirect:/productos";
    }

    @GetMapping("/login")
    public String login(@RequestParam(required = false) String salio, HttpSession sesion,
                        Authentication autenticacion, Model modelo) {
        // Si ya inicio sesion, no vuelve a ver el login
        if (autenticacion != null && autenticacion.isAuthenticated()) {
            return "redirect:/productos";
        }

        Object error = sesion.getAttribute("loginError");
        if (error != null) {
            modelo.addAttribute("error", error);
            sesion.removeAttribute("loginError");
        }
        // Si hay mas de un punto de venta, el login pregunta en cual se trabaja
        try {
            modelo.addAttribute("puntos", puntos.activos());
        } catch (DataAccessException e) {
            modelo.addAttribute("puntos", List.<PuntoVenta>of());
            if (error == null) {
                modelo.addAttribute("error", errores.mensaje(e));
            }
        }
        modelo.addAttribute("salio", salio != null);
        return "login";
    }

    /** Cerrar sesion: solo si el empleado no tiene la caja abierta. */
    @PostMapping("/salir")
    public String salir(@AuthenticationPrincipal UsuarioSistema usuario, Authentication autenticacion,
                        HttpServletRequest request, HttpServletResponse response, RedirectAttributes redireccion) {
        try {
            CajaAbierta abierta = cajas.abiertaDe(usuario.id(), null).orElse(null);
            if (abierta != null) {
                redireccion.addFlashAttribute("error",
                        "No puedes cerrar sesión con la caja abierta (" + abierta.puntoVenta()
                        + "). Ciérrala primero.");
                return "redirect:/caja";
            }
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
            return "redirect:/caja";
        }
        new SecurityContextLogoutHandler().logout(request, response, autenticacion);
        return "redirect:/login?salio";
    }
}
