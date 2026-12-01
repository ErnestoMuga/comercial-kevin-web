package kevin.web.controlador;

import java.time.LocalDate;
import java.time.format.DateTimeParseException;

import org.springframework.dao.DataAccessException;
import org.springframework.http.CacheControl;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.web.util.HtmlUtils;

import java.nio.charset.StandardCharsets;

import kevin.web.reportes.ReporteCatalogo;
import kevin.web.reportes.ReporteDef;
import kevin.web.reportes.ReportePdfRepositorio;
import kevin.web.reportes.ReportePdfServicio;
import kevin.web.reportes.TablaReporte;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;

/**
 * Modulo de reportes en PDF: lista de los 35 reportes, visor con el PDF incrustado y descarga.
 * Los reportes basicos B01 a B05 los ve cualquier empleado; el resto, solo el administrador
 * (Oracle tambien lo valida dentro de cada procedimiento).
 */
@Controller
@RequestMapping("/reportes-pdf")
public class ReportePdfController {

    private final ReportePdfRepositorio repositorio;
    private final ReportePdfServicio servicioPdf;
    private final Errores errores;

    public ReportePdfController(ReportePdfRepositorio repositorio, ReportePdfServicio servicioPdf, Errores errores) {
        this.repositorio = repositorio;
        this.servicioPdf = servicioPdf;
        this.errores = errores;
    }

    /** Lista de reportes agrupados por categoria. */
    @GetMapping
    public String lista(@AuthenticationPrincipal UsuarioSistema usuario, Model modelo) {
        modelo.addAttribute("grupos", ReporteCatalogo.agrupados(usuario.admin()));
        return "reportes_pdf/index";
    }

    /** Pagina del reporte: filtros, boton de descarga y el PDF incrustado. */
    @GetMapping("/{codigo}")
    public String ver(@PathVariable String codigo,
                      @RequestParam(defaultValue = "") String desde,
                      @RequestParam(defaultValue = "") String hasta,
                      @AuthenticationPrincipal UsuarioSistema usuario, Model modelo) {
        ReporteDef def = definicion(codigo, usuario);
        LocalDate[] rango = rango(def, desde, hasta);
        LocalDate hoy = LocalDate.now();
        modelo.addAttribute("def", def);
        modelo.addAttribute("desde", rango[0].toString());
        modelo.addAttribute("hasta", rango[1].toString());
        modelo.addAttribute("hace7", hoy.minusDays(6).toString());
        modelo.addAttribute("hace30", hoy.minusDays(29).toString());
        modelo.addAttribute("hace90", hoy.minusDays(89).toString());
        modelo.addAttribute("inicioAno", hoy.withDayOfYear(1).toString());
        modelo.addAttribute("hoy", hoy.toString());
        return "reportes_pdf/ver";
    }

    /** El PDF en si: se muestra incrustado (inline) o se descarga (descargar=true). */
    @GetMapping("/{codigo}/archivo")
    public ResponseEntity<byte[]> archivo(@PathVariable String codigo,
                                          @RequestParam(defaultValue = "") String desde,
                                          @RequestParam(defaultValue = "") String hasta,
                                          @RequestParam(defaultValue = "false") boolean descargar,
                                          @AuthenticationPrincipal UsuarioSistema usuario) {
        ReporteDef def = definicion(codigo, usuario);
        LocalDate[] rango = rango(def, desde, hasta);
        try {
            TablaReporte tabla = repositorio.ejecutar(def, usuario.id(),
                    def.usaFechas() ? rango[0] : null, def.usaFechas() ? rango[1] : null);
            byte[] pdf = servicioPdf.generar(def, tabla, usuario.nombre(),
                    def.usaFechas() ? rango[0] : null, def.usaFechas() ? rango[1] : null);
            ContentDisposition disposicion = (descargar ? ContentDisposition.attachment() : ContentDisposition.inline())
                    .filename(def.nombreArchivo()).build();
            return ResponseEntity.ok()
                    .header(HttpHeaders.CONTENT_DISPOSITION, disposicion.toString())
                    .cacheControl(CacheControl.noStore())
                    .contentType(MediaType.APPLICATION_PDF)
                    .body(pdf);
        } catch (DataAccessException | IllegalStateException e) {
            // Dentro del visor se ve este mensaje en lugar del PDF
            String mensaje = (e instanceof DataAccessException) ? errores.mensaje(e) : e.getMessage();
            String html = "<!DOCTYPE html><html lang=\"es\"><head><meta charset=\"UTF-8\"></head>"
                    + "<body style=\"font-family:Arial,sans-serif;padding:32px;color:#334155\">"
                    + "<h3 style=\"color:#b91c1c\">No se pudo generar el reporte</h3><p>"
                    + HtmlUtils.htmlEscape(mensaje == null ? "Error desconocido." : mensaje)
                    + "</p></body></html>";
            return ResponseEntity.status(HttpStatus.UNPROCESSABLE_ENTITY)
                    .contentType(new MediaType("text", "html", StandardCharsets.UTF_8))
                    .body(html.getBytes(StandardCharsets.UTF_8));
        }
    }

    // ------------------------------------------------------------------ apoyo
    private ReporteDef definicion(String codigo, UsuarioSistema usuario) {
        ReporteDef def = ReporteCatalogo.buscar(codigo)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Reporte no encontrado."));
        if (def.soloAdmin() && !usuario.admin()) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Este reporte es solo para el administrador.");
        }
        return def;
    }

    /** Rango pedido; si falta, los ultimos N dias (N depende del reporte). */
    private LocalDate[] rango(ReporteDef def, String desdeTexto, String hastaTexto) {
        LocalDate hoy = LocalDate.now();
        LocalDate h = fecha(hastaTexto);
        LocalDate d = fecha(desdeTexto);
        if (h == null) {
            h = hoy;
        }
        if (d == null) {
            d = h.minusDays(diasPorDefecto(def) - 1L);
        }
        if (h.isBefore(d)) {
            LocalDate tmp = d;
            d = h;
            h = tmp;
        }
        return new LocalDate[] {d, h};
    }

    private int diasPorDefecto(ReporteDef def) {
        return switch (def.codigo()) {
            case "K07" -> 90;
            case "B08" -> 365;
            default -> 30;
        };
    }

    private LocalDate fecha(String texto) {
        try {
            return texto == null || texto.isBlank() ? null : LocalDate.parse(texto.trim());
        } catch (DateTimeParseException e) {
            return null;
        }
    }
}
