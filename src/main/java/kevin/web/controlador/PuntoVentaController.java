package kevin.web.controlador;

import java.math.BigDecimal;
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
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import kevin.web.modelo.PuntoVenta;
import kevin.web.repositorio.CajaRepositorio;
import kevin.web.repositorio.PuntoVentaRepositorio;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;
import kevin.web.util.Formato;

/** Administracion de puntos de venta y del fondo fijo de caja (solo ADMIN, ver SeguridadConfig). */
@Controller
@RequestMapping("/puntos-venta")
public class PuntoVentaController {

    private final PuntoVentaRepositorio puntos;
    private final CajaRepositorio cajas;
    private final Errores errores;

    public PuntoVentaController(PuntoVentaRepositorio puntos, CajaRepositorio cajas, Errores errores) {
        this.puntos = puntos;
        this.cajas = cajas;
        this.errores = errores;
    }

    @GetMapping
    public String lista(@AuthenticationPrincipal UsuarioSistema usuario, Model modelo) {
        try {
            List<PuntoVenta> todos = puntos.todos(usuario.id());
            modelo.addAttribute("puntos", todos);
            modelo.addAttribute("activos", todos.stream().filter(PuntoVenta::activo).count());
            modelo.addAttribute("fondo", puntos.fondo());
        } catch (DataAccessException e) {
            modelo.addAttribute("puntos", List.<PuntoVenta>of());
            modelo.addAttribute("activos", 0L);
            modelo.addAttribute("fondo", BigDecimal.ZERO);
            modelo.addAttribute("error", errores.mensaje(e));
        }
        return "puntos_venta/lista";
    }

    @PostMapping("/cantidad")
    public String cantidad(@RequestParam int cantidad, @AuthenticationPrincipal UsuarioSistema usuario,
                           RedirectAttributes redireccion) {
        try {
            puntos.fijarCantidad(usuario.id(), cantidad);
            redireccion.addFlashAttribute("ok", "Cantidad de puntos de venta actualizada.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/puntos-venta";
    }

    @PostMapping("/{id}/nombre")
    public String nombre(@PathVariable long id, @RequestParam String nombre,
                         @AuthenticationPrincipal UsuarioSistema usuario, RedirectAttributes redireccion) {
        try {
            puntos.renombrar(usuario.id(), id, nombre);
            redireccion.addFlashAttribute("ok", "Nombre actualizado.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/puntos-venta";
    }

    @PostMapping("/fondo")
    public String fondo(@RequestParam String monto, @AuthenticationPrincipal UsuarioSistema usuario,
                        RedirectAttributes redireccion) {
        BigDecimal valor = Formato.aDecimal(monto);
        if (valor == null) {
            redireccion.addFlashAttribute("error", "Escribe el fondo de caja con números.");
            return "redirect:/puntos-venta";
        }
        try {
            puntos.fijarFondo(usuario.id(), valor);
            redireccion.addFlashAttribute("ok", "Fondo de caja actualizado. Se usa desde la próxima apertura del día.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/puntos-venta";
    }

    /** Cierra una caja que quedo abierta (por ejemplo, un vendedor que se fue sin cerrarla). */
    @PostMapping("/caja/{idCaja}/cerrar")
    public String cerrarForzado(@PathVariable long idCaja, @RequestParam String contado,
                                @RequestParam(defaultValue = "") String motivo,
                                @AuthenticationPrincipal UsuarioSistema usuario, RedirectAttributes redireccion) {
        BigDecimal valor = Formato.aDecimal(contado);
        if (valor == null) {
            redireccion.addFlashAttribute("error", "Escribe el efectivo contado con números.");
            return "redirect:/puntos-venta";
        }
        try {
            cajas.cerrarForzado(usuario.id(), idCaja, valor, motivo);
            redireccion.addFlashAttribute("ok", "Caja cerrada por el administrador.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/puntos-venta";
    }
}
