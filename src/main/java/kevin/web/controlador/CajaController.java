package kevin.web.controlador;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.List;

import org.springframework.dao.DataAccessException;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.SessionAttribute;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import kevin.web.modelo.CajaAbierta;
import kevin.web.modelo.CajaActual;
import kevin.web.modelo.CajaCierre;
import kevin.web.modelo.RetiroDia;
import kevin.web.repositorio.CajaRepositorio;
import kevin.web.seguridad.PuntoVentaSesion;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;
import kevin.web.util.Formato;

/**
 * Apertura y cierre de la caja del punto de venta elegido al iniciar sesion.
 * El monto de apertura lo decide Oracle (fondo fijo o saldo que dejo el turno anterior del dia).
 */
@Controller
@RequestMapping("/caja")
public class CajaController {

    private final CajaRepositorio cajas;
    private final Errores errores;

    public CajaController(CajaRepositorio cajas, Errores errores) {
        this.cajas = cajas;
        this.errores = errores;
    }

    @GetMapping
    public String estado(@AuthenticationPrincipal UsuarioSistema usuario,
                         @SessionAttribute(PuntoVentaSesion.ATRIBUTO) PuntoVentaSesion pv, Model modelo) {
        try {
            CajaActual caja = cajas.actual(usuario.id(), pv.id()).orElse(null);
            modelo.addAttribute("caja", caja);
            if (caja == null) {
                modelo.addAttribute("montoApertura", cajas.proximaApertura(pv.id()));
                // Si el empleado ya tiene una caja abierta en otro punto de venta, no puede abrir esta
                CajaAbierta otra = cajas.abiertaDe(usuario.id(), null).orElse(null);
                modelo.addAttribute("otraCaja", otra);
            }
        } catch (DataAccessException e) {
            modelo.addAttribute("error", errores.mensaje(e));
        }
        return "caja/estado";
    }

    @PostMapping("/abrir")
    public String abrir(@AuthenticationPrincipal UsuarioSistema usuario,
                        @SessionAttribute(PuntoVentaSesion.ATRIBUTO) PuntoVentaSesion pv,
                        RedirectAttributes redireccion) {
        try {
            cajas.abrir(usuario.id(), pv.id());
            redireccion.addFlashAttribute("ok", "Caja abierta. ¡Buen turno!");
            return "redirect:/ventas/nueva";
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
            return "redirect:/caja";
        }
    }

    @PostMapping("/cerrar")
    public String cerrar(@RequestParam String contado, @RequestParam(defaultValue = "") String observacion,
                         @AuthenticationPrincipal UsuarioSistema usuario, RedirectAttributes redireccion) {
        BigDecimal valor = Formato.aDecimal(contado);
        if (valor == null) {
            redireccion.addFlashAttribute("error", "Escribe el efectivo contado con números (puede ser 0).");
            return "redirect:/caja";
        }
        try {
            long id = cajas.cerrar(usuario.id(), valor, observacion.isBlank() ? null : observacion.trim());
            redireccion.addFlashAttribute("ok", "Caja cerrada. Ya puedes cerrar sesión.");
            return "redirect:/caja/" + id;
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
            return "redirect:/caja";
        }
    }

    @GetMapping("/historial")
    public String historial(@RequestParam(defaultValue = "") String desde,
                            @RequestParam(defaultValue = "") String hasta,
                            @AuthenticationPrincipal UsuarioSistema usuario, Model modelo) {
        try {
            modelo.addAttribute("cajas", cajas.listar(usuario.id(), fecha(desde), fecha(hasta)));
            if (usuario.admin()) {
                modelo.addAttribute("retiros", cajas.retiros(usuario.id(), fecha(desde), fecha(hasta)));
            }
        } catch (DataAccessException e) {
            modelo.addAttribute("cajas", List.<CajaCierre>of());
            modelo.addAttribute("retiros", List.<RetiroDia>of());
            modelo.addAttribute("error", errores.mensaje(e));
        }
        modelo.addAttribute("desde", desde);
        modelo.addAttribute("hasta", hasta);
        return "caja/historial";
    }

    @GetMapping("/{id}")
    public String detalle(@PathVariable long id, @AuthenticationPrincipal UsuarioSistema usuario,
                          Model modelo, RedirectAttributes redireccion) {
        try {
            CajaCierre caja = cajas.obtener(usuario.id(), id).orElse(null);
            if (caja == null) {
                redireccion.addFlashAttribute("error", "La caja no existe.");
                return "redirect:/caja/historial";
            }
            if (!caja.cerrada()) {
                return "redirect:/caja";   // la caja abierta se ve en su pantalla de estado
            }
            modelo.addAttribute("c", caja);
            return "caja/cierre";
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
            return "redirect:/caja/historial";
        }
    }

    private static LocalDate fecha(String texto) {
        try {
            return texto == null || texto.isBlank() ? null : LocalDate.parse(texto);
        } catch (DateTimeParseException e) {
            return null;
        }
    }
}
