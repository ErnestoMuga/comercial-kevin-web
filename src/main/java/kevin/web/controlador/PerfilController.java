package kevin.web.controlador;

import org.springframework.dao.DataAccessException;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;

import kevin.web.repositorio.PerfilRepositorio;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;

/** "Mi informacion personal": cada empleado ve sus propios datos y su actividad de ingreso. */
@Controller
@RequestMapping("/mi-perfil")
public class PerfilController {

    private final PerfilRepositorio perfiles;
    private final Errores errores;

    public PerfilController(PerfilRepositorio perfiles, Errores errores) {
        this.perfiles = perfiles;
        this.errores = errores;
    }

    @GetMapping
    public String ver(@AuthenticationPrincipal UsuarioSistema usuario, Model modelo) {
        try {
            modelo.addAttribute("perfil", perfiles.miInformacion(usuario.id()));
            modelo.addAttribute("accesos", perfiles.misAccesos(usuario.id()));
        } catch (DataAccessException e) {
            modelo.addAttribute("error", errores.mensaje(e));
        }
        return "cuenta/perfil";
    }
}
