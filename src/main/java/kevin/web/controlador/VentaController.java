package kevin.web.controlador;

import java.time.LocalDate;
import java.util.List;

import org.springframework.beans.factory.annotation.Value;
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

import kevin.web.modelo.VentaCabecera;
import kevin.web.modelo.VentaResumen;
import kevin.web.repositorio.CajaRepositorio;
import kevin.web.repositorio.VentaRepositorio;
import kevin.web.seguridad.PuntoVentaSesion;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;
import kevin.web.util.NumeroALetras;

/** Pantalla de nueva venta (la pagina que carga React) e historial de ventas. */
@Controller
@RequestMapping("/ventas")
public class VentaController {

    private final VentaRepositorio ventas;
    private final CajaRepositorio cajas;
    private final Errores errores;

    private final String negocioNombre;
    private final String negocioRuc;
    private final String negocioDireccion;
    private final String negocioTelefono;

    public VentaController(VentaRepositorio ventas, CajaRepositorio cajas, Errores errores,
                           @Value("${negocio.nombre:COMERCIAL KEVIN}") String negocioNombre,
                           @Value("${negocio.ruc:}") String negocioRuc,
                           @Value("${negocio.direccion:}") String negocioDireccion,
                           @Value("${negocio.telefono:}") String negocioTelefono) {
        this.ventas = ventas;
        this.cajas = cajas;
        this.errores = errores;
        this.negocioNombre = negocioNombre;
        this.negocioRuc = negocioRuc;
        this.negocioDireccion = negocioDireccion;
        this.negocioTelefono = negocioTelefono;
    }

    /** Solo entrega la pagina; el contenido lo dibuja React (static/venta/). */
    @GetMapping("/nueva")
    public String nueva(@AuthenticationPrincipal UsuarioSistema usuario,
                        @SessionAttribute(PuntoVentaSesion.ATRIBUTO) PuntoVentaSesion pv,
                        RedirectAttributes redireccion) {
        // Para vender hace falta tener la caja abierta; lo demas del sistema se usa sin caja
        try {
            if (cajas.abiertaDe(usuario.id(), pv.id()).isEmpty()) {
                redireccion.addFlashAttribute("aviso", "Abre tu caja para poder vender.");
                return "redirect:/caja";
            }
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
            return "redirect:/caja";
        }
        return "ventas/nueva";
    }

    @GetMapping
    public String historial(@RequestParam(defaultValue = "") String desde,
                            @RequestParam(defaultValue = "") String hasta,
                            @RequestParam(defaultValue = "") String estado,
                            @AuthenticationPrincipal UsuarioSistema usuario, Model modelo) {
        LocalDate d = fecha(desde);
        LocalDate h = fecha(hasta);
        try {
            List<VentaResumen> lista = ventas.listar(usuario.id(), d, h, estado.isBlank() ? null : estado);
            modelo.addAttribute("ventas", lista);
            modelo.addAttribute("totalVigente", lista.stream().filter(v -> !v.anulada())
                    .map(VentaResumen::total).reduce(java.math.BigDecimal.ZERO, java.math.BigDecimal::add));
        } catch (DataAccessException e) {
            modelo.addAttribute("ventas", List.<VentaResumen>of());
            modelo.addAttribute("error", errores.mensaje(e));
        }
        modelo.addAttribute("desde", desde);
        modelo.addAttribute("hasta", hasta);
        modelo.addAttribute("estado", estado);
        return "ventas/historial";
    }

    @GetMapping("/{id}")
    public String ver(@PathVariable long id, @AuthenticationPrincipal UsuarioSistema usuario,
                      Model modelo, RedirectAttributes redireccion) {
        try {
            // El ticket valida los permisos: un vendedor no puede ver ventas ajenas.
            String ticket = ventas.ticket(usuario.id(), id);
            VentaCabecera cabecera = ventas.cabecera(id).orElse(null);
            if (cabecera == null) {
                redireccion.addFlashAttribute("error", "La venta no existe.");
                return "redirect:/ventas";
            }
            modelo.addAttribute("venta", cabecera);
            modelo.addAttribute("lineas", ventas.detalle(id));
            modelo.addAttribute("ticket", ticket);
            return "ventas/detalle";
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
            return "redirect:/ventas";
        }
    }

    /** Comprobante en hoja A4 listo para imprimir o guardar como PDF. */
    @GetMapping("/{id}/comprobante")
    public String comprobante(@PathVariable long id, @AuthenticationPrincipal UsuarioSistema usuario,
                              Model modelo, RedirectAttributes redireccion) {
        try {
            ventas.ticket(usuario.id(), id); // valida permisos: un vendedor no ve ventas ajenas
            VentaCabecera cabecera = ventas.cabecera(id).orElse(null);
            if (cabecera == null) {
                redireccion.addFlashAttribute("error", "La venta no existe.");
                return "redirect:/ventas";
            }
            modelo.addAttribute("venta", cabecera);
            modelo.addAttribute("lineas", ventas.detalle(id));
            modelo.addAttribute("enLetras", NumeroALetras.soles(cabecera.total()));
            modelo.addAttribute("negocioNombre", negocioNombre);
            modelo.addAttribute("negocioSiglas", siglas(negocioNombre));
            modelo.addAttribute("negocioRuc", negocioRuc);
            modelo.addAttribute("negocioDireccion", negocioDireccion);
            modelo.addAttribute("negocioTelefono", negocioTelefono);
            return "ventas/comprobante";
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
            return "redirect:/ventas";
        }
    }

    /** Solo ADMIN (lo exige SeguridadConfig y tambien Oracle). Devuelve el stock. */
    @PostMapping("/{id}/anular")
    public String anular(@PathVariable long id, @RequestParam String motivo,
                         @AuthenticationPrincipal UsuarioSistema usuario, RedirectAttributes redireccion) {
        try {
            ventas.anular(usuario.id(), id, motivo);
            redireccion.addFlashAttribute("ok", "Venta anulada. El stock fue devuelto al inventario.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/ventas/" + id;
    }

    /** Iniciales para el logo: "Comercial Kevin" -> "CK". */
    private static String siglas(String nombre) {
        StringBuilder sb = new StringBuilder();
        for (String palabra : nombre.trim().split("\\s+")) {
            if (!palabra.isEmpty() && sb.length() < 2) {
                sb.append(Character.toUpperCase(palabra.charAt(0)));
            }
        }
        return sb.length() == 0 ? "K" : sb.toString();
    }

    private static LocalDate fecha(String texto) {
        try {
            return texto == null || texto.isBlank() ? null : LocalDate.parse(texto);
        } catch (java.time.format.DateTimeParseException e) {
            return null;
        }
    }
}
