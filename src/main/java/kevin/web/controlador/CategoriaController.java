package kevin.web.controlador;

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

import kevin.web.modelo.Categoria;
import kevin.web.repositorio.CategoriaRepositorio;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;

/** Administracion de categorias (solo ADMIN: lo exige Spring Security y tambien Oracle). */
@Controller
@RequestMapping("/categorias")
public class CategoriaController {

    private final CategoriaRepositorio categorias;
    private final Errores errores;

    public CategoriaController(CategoriaRepositorio categorias, Errores errores) {
        this.categorias = categorias;
        this.errores = errores;
    }

    @GetMapping
    public String listar(@RequestParam(defaultValue = "") String q,
                         @RequestParam(defaultValue = "activos") String estado,
                         Model modelo) {
        try {
            modelo.addAttribute("categorias",
                    categorias.listar(q.isBlank() ? null : q.trim(), !"todos".equals(estado)));
        } catch (DataAccessException e) {
            modelo.addAttribute("categorias", List.<Categoria>of());
            modelo.addAttribute("error", errores.mensaje(e));
        }
        modelo.addAttribute("q", q);
        modelo.addAttribute("estado", estado);
        return "categorias/lista";
    }

    @PostMapping
    public String crear(@RequestParam String nombre, @AuthenticationPrincipal UsuarioSistema usuario,
                        RedirectAttributes redireccion) {
        try {
            categorias.insertar(usuario.id(), nombre);
            redireccion.addFlashAttribute("ok", "Categoría creada.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/categorias";
    }

    @PostMapping("/{id}")
    public String actualizar(@PathVariable long id, @RequestParam String nombre,
                             @AuthenticationPrincipal UsuarioSistema usuario, RedirectAttributes redireccion) {
        try {
            categorias.actualizar(usuario.id(), id, nombre);
            redireccion.addFlashAttribute("ok", "Categoría actualizada.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/categorias";
    }

    @PostMapping("/{id}/estado")
    public String cambiarEstado(@PathVariable long id, @RequestParam String estado,
                                @AuthenticationPrincipal UsuarioSistema usuario, RedirectAttributes redireccion) {
        try {
            categorias.cambiarEstado(usuario.id(), id, estado);
            redireccion.addFlashAttribute("ok", "I".equals(estado) ? "Categoría desactivada." : "Categoría activada.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/categorias";
    }
}
