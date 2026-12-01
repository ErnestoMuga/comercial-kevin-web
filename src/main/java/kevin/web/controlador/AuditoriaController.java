package kevin.web.controlador;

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

import kevin.web.modelo.AccesoRegistro;
import kevin.web.modelo.CambioAuditoria;
import kevin.web.repositorio.AuditoriaRepositorio;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;

/** Consulta de la auditoria de cambios y del registro de accesos (solo ADMIN). */
@Controller
@RequestMapping("/auditoria")
public class AuditoriaController {

    private final AuditoriaRepositorio auditoria;
    private final Errores errores;

    public AuditoriaController(AuditoriaRepositorio auditoria, Errores errores) {
        this.auditoria = auditoria;
        this.errores = errores;
    }

    @GetMapping
    public String ver(@RequestParam(defaultValue = "cambios") String vista,
                      @RequestParam(defaultValue = "") String desde,
                      @RequestParam(defaultValue = "") String hasta,
                      @RequestParam(defaultValue = "") String tabla,
                      @RequestParam(defaultValue = "") String resultado,
                      @AuthenticationPrincipal UsuarioSistema usuario, Model modelo) {
        boolean accesos = "accesos".equals(vista);
        LocalDate d = fecha(desde);
        LocalDate h = fecha(hasta);
        try {
            if (accesos) {
                modelo.addAttribute("accesos", auditoria.accesos(usuario.id(), d, h,
                        resultado.isBlank() ? null : resultado));
                modelo.addAttribute("cambios", List.<CambioAuditoria>of());
            } else {
                modelo.addAttribute("cambios", auditoria.cambios(usuario.id(), d, h,
                        tabla.isBlank() ? null : tabla));
                modelo.addAttribute("accesos", List.<AccesoRegistro>of());
            }
        } catch (DataAccessException e) {
            modelo.addAttribute("cambios", List.<CambioAuditoria>of());
            modelo.addAttribute("accesos", List.<AccesoRegistro>of());
            modelo.addAttribute("error", errores.mensaje(e));
        }
        modelo.addAttribute("vista", accesos ? "accesos" : "cambios");
        modelo.addAttribute("desde", desde);
        modelo.addAttribute("hasta", hasta);
        modelo.addAttribute("tabla", tabla);
        modelo.addAttribute("resultado", resultado);
        return "auditoria/lista";
    }

    private static LocalDate fecha(String texto) {
        try {
            return texto == null || texto.isBlank() ? null : LocalDate.parse(texto);
        } catch (DateTimeParseException e) {
            return null;
        }
    }
}
