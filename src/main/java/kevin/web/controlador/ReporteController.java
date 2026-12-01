package kevin.web.controlador;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.List;

import org.springframework.dao.DataAccessException;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;

import kevin.web.modelo.VentaDia;
import kevin.web.repositorio.ReporteRepositorio;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;

/** Reportes de ventas para el administrador. */
@Controller
@RequestMapping("/reportes")
public class ReporteController {

    private final ReporteRepositorio reportes;
    private final Errores errores;

    public ReporteController(ReporteRepositorio reportes, Errores errores) {
        this.reportes = reportes;
        this.errores = errores;
    }

    @GetMapping
    public String ver(@RequestParam(defaultValue = "7d") String rango,
                      @RequestParam(defaultValue = "") String desde,
                      @RequestParam(defaultValue = "") String hasta,
                      @AuthenticationPrincipal UsuarioSistema usuario, Model modelo) {
        LocalDate hoy = LocalDate.now();
        LocalDate d;
        LocalDate h = hoy;
        switch (rango) {
            case "hoy" -> d = hoy;
            case "mes" -> d = hoy.withDayOfMonth(1);
            case "30d" -> d = hoy.minusDays(29);
            case "rango" -> {
                d = fecha(desde);
                h = fecha(hasta);
                if (d == null) {
                    d = hoy.minusDays(6);
                }
                if (h == null) {
                    h = hoy;
                }
                if (h.isBefore(d)) {
                    LocalDate tmp = d;
                    d = h;
                    h = tmp;
                }
            }
            default -> {
                rango = "7d";
                d = hoy.minusDays(6);
            }
        }

        try {
            List<VentaDia> dias = reportes.porDia(usuario.id(), d, h);
            BigDecimal total = dias.stream().map(VentaDia::total).reduce(BigDecimal.ZERO, BigDecimal::add);
            int ventas = dias.stream().mapToInt(VentaDia::ventas).sum();
            int anuladas = dias.stream().mapToInt(VentaDia::anuladas).sum();
            BigDecimal maximo = dias.stream().map(VentaDia::total).max(BigDecimal::compareTo).orElse(BigDecimal.ZERO);

            modelo.addAttribute("dias", dias);
            modelo.addAttribute("totalVendido", total);
            modelo.addAttribute("numVentas", ventas);
            modelo.addAttribute("anuladas", anuladas);
            modelo.addAttribute("ticketPromedio", ventas == 0 ? BigDecimal.ZERO
                    : total.divide(BigDecimal.valueOf(ventas), 2, RoundingMode.HALF_UP));
            modelo.addAttribute("maximo", maximo);
            modelo.addAttribute("medios", reportes.porMedioPago(usuario.id(), d, h));
            modelo.addAttribute("vendedores", reportes.porVendedor(usuario.id(), d, h));
            modelo.addAttribute("top", reportes.productosTop(usuario.id(), d, h, 10));
            modelo.addAttribute("stockBajo", reportes.stockBajo(usuario.id()));
        } catch (DataAccessException e) {
            modelo.addAttribute("error", errores.mensaje(e));
            modelo.addAttribute("dias", List.of());
            modelo.addAttribute("totalVendido", BigDecimal.ZERO);
            modelo.addAttribute("numVentas", 0);
            modelo.addAttribute("anuladas", 0);
            modelo.addAttribute("ticketPromedio", BigDecimal.ZERO);
            modelo.addAttribute("maximo", BigDecimal.ZERO);
            modelo.addAttribute("medios", List.of());
            modelo.addAttribute("vendedores", List.of());
            modelo.addAttribute("top", List.of());
            modelo.addAttribute("stockBajo", List.of());
        }
        modelo.addAttribute("rango", rango);
        modelo.addAttribute("desde", d.toString());
        modelo.addAttribute("hasta", h.toString());
        return "reportes/index";
    }

    private static LocalDate fecha(String texto) {
        try {
            return texto == null || texto.isBlank() ? null : LocalDate.parse(texto);
        } catch (DateTimeParseException e) {
            return null;
        }
    }
}
