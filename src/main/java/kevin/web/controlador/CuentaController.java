package kevin.web.controlador;

import org.springframework.dao.DataAccessException;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import kevin.web.repositorio.EmpleadoRepositorio;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;

/** Cualquier empleado puede cambiar su propia contrasena. */
@Controller
@RequestMapping("/mi-clave")
public class CuentaController {

    private final EmpleadoRepositorio empleados;
    private final Errores errores;

    public CuentaController(EmpleadoRepositorio empleados, Errores errores) {
        this.empleados = empleados;
        this.errores = errores;
    }

    @GetMapping
    public String formulario() {
        return "cuenta/clave";
    }

    @PostMapping
    public String cambiar(@RequestParam String actual, @RequestParam String nueva, @RequestParam String repetir,
                          @AuthenticationPrincipal UsuarioSistema usuario, Model modelo,
                          RedirectAttributes redireccion) {
        if (!nueva.equals(repetir)) {
            modelo.addAttribute("error", "Las contraseñas nuevas no coinciden.");
            return "cuenta/clave";
        }
        try {
            empleados.cambiarMiClave(usuario.id(), actual, nueva);
            redireccion.addFlashAttribute("ok", "Tu contraseña fue actualizada.");
            return "redirect:/productos";
        } catch (DataAccessException e) {
            modelo.addAttribute("error", errores.mensaje(e));
            return "cuenta/clave";
        }
    }
}
