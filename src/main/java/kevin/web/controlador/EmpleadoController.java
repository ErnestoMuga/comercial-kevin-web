package kevin.web.controlador;

import java.util.List;
import java.util.Locale;
import java.util.Optional;

import org.springframework.dao.DataAccessException;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.ModelAttribute;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import kevin.web.modelo.EmpleadoDetalle;
import kevin.web.repositorio.EmpleadoRepositorio;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;

/** Administracion de empleados (solo ADMIN). Las reglas finales las valida PKG_EMPLEADO en Oracle. */
@Controller
@RequestMapping("/empleados")
public class EmpleadoController {

    private final EmpleadoRepositorio empleados;
    private final Errores errores;

    public EmpleadoController(EmpleadoRepositorio empleados, Errores errores) {
        this.empleados = empleados;
        this.errores = errores;
    }

    @GetMapping
    public String listar(@RequestParam(defaultValue = "") String q,
                         @RequestParam(defaultValue = "") String rol,
                         @RequestParam(defaultValue = "activos") String estado,
                         @AuthenticationPrincipal UsuarioSistema usuario, Model modelo) {
        try {
            modelo.addAttribute("empleados", empleados.listar(usuario.id(), q.isBlank() ? null : q.trim(),
                    rol.isBlank() ? null : rol, !"todos".equals(estado)));
        } catch (DataAccessException e) {
            modelo.addAttribute("empleados", List.<EmpleadoDetalle>of());
            modelo.addAttribute("error", errores.mensaje(e));
        }
        modelo.addAttribute("q", q);
        modelo.addAttribute("rol", rol);
        modelo.addAttribute("estado", estado);
        return "empleados/lista";
    }

    @GetMapping("/nuevo")
    public String nuevo(Model modelo) {
        return formulario(modelo, new EmpleadoForm(), false);
    }

    @PostMapping
    public String crear(@ModelAttribute("form") EmpleadoForm form, @AuthenticationPrincipal UsuarioSistema usuario,
                        Model modelo, RedirectAttributes redireccion) {
        String problema = validarNuevo(form);
        if (problema != null) {
            modelo.addAttribute("error", problema);
            return formulario(modelo, form, false);
        }
        try {
            empleados.insertar(usuario.id(), form.getDni(), form.getNombres(), form.getApellidos(),
                    form.getTelefono(), form.getUsuario().trim().toLowerCase(Locale.ROOT),
                    form.getClave(), form.getRol());
            redireccion.addFlashAttribute("ok", "Empleado registrado.");
            return "redirect:/empleados";
        } catch (DataAccessException e) {
            modelo.addAttribute("error", errores.mensaje(e));
            return formulario(modelo, form, false);
        }
    }

    @GetMapping("/{id}/editar")
    public String editar(@PathVariable long id, @AuthenticationPrincipal UsuarioSistema usuario,
                         Model modelo, RedirectAttributes redireccion) {
        try {
            // Oracle no tiene una consulta por id: se lee la lista (pocos empleados) y se elige el pedido
            Optional<EmpleadoDetalle> empleado = empleados.listar(usuario.id(), null, null, false).stream()
                    .filter(e -> e.id() == id).findFirst();
            if (empleado.isEmpty()) {
                redireccion.addFlashAttribute("error", "El empleado no existe.");
                return "redirect:/empleados";
            }
            return formulario(modelo, EmpleadoForm.de(empleado.get()), true);
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
            return "redirect:/empleados";
        }
    }

    @PostMapping("/{id}")
    public String actualizar(@PathVariable long id, @ModelAttribute("form") EmpleadoForm form,
                             @AuthenticationPrincipal UsuarioSistema usuario,
                             Model modelo, RedirectAttributes redireccion) {
        form.setId(id);
        if (vacio(form.getNombres()) || vacio(form.getApellidos())) {
            modelo.addAttribute("error", "Ingresa los nombres y los apellidos.");
            return formulario(modelo, form, true);
        }
        try {
            empleados.actualizar(usuario.id(), id, form.getNombres(), form.getApellidos(),
                    form.getTelefono(), form.getRol());
            redireccion.addFlashAttribute("ok", "Empleado actualizado.");
            return "redirect:/empleados";
        } catch (DataAccessException e) {
            modelo.addAttribute("error", errores.mensaje(e));
            return formulario(modelo, form, true);
        }
    }

    @PostMapping("/{id}/estado")
    public String cambiarEstado(@PathVariable long id, @RequestParam String estado,
                                @AuthenticationPrincipal UsuarioSistema usuario, RedirectAttributes redireccion) {
        try {
            empleados.cambiarEstado(usuario.id(), id, estado);
            redireccion.addFlashAttribute("ok", "I".equals(estado) ? "Empleado desactivado." : "Empleado activado.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/empleados";
    }

    @PostMapping("/{id}/desbloquear")
    public String desbloquear(@PathVariable long id, @AuthenticationPrincipal UsuarioSistema usuario,
                              RedirectAttributes redireccion) {
        try {
            empleados.desbloquear(usuario.id(), id);
            redireccion.addFlashAttribute("ok", "Cuenta desbloqueada.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/empleados";
    }

    @PostMapping("/{id}/clave")
    public String restablecerClave(@PathVariable long id, @RequestParam String clave, @RequestParam String clave2,
                                   @AuthenticationPrincipal UsuarioSistema usuario, RedirectAttributes redireccion) {
        if (!clave.equals(clave2)) {
            redireccion.addFlashAttribute("error", "Las contraseñas no coinciden.");
            return "redirect:/empleados";
        }
        try {
            empleados.restablecerClave(usuario.id(), id, clave);
            redireccion.addFlashAttribute("ok", "Contraseña actualizada.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/empleados";
    }

    private String formulario(Model modelo, EmpleadoForm form, boolean edicion) {
        modelo.addAttribute("form", form);
        modelo.addAttribute("edicion", edicion);
        return "empleados/form";
    }

    private static boolean vacio(String texto) {
        return texto == null || texto.isBlank();
    }

    private String validarNuevo(EmpleadoForm form) {
        if (vacio(form.getDni())) {
            return "Ingresa el DNI del empleado.";
        }
        if (vacio(form.getNombres()) || vacio(form.getApellidos())) {
            return "Ingresa los nombres y los apellidos.";
        }
        if (vacio(form.getUsuario())) {
            return "Ingresa el nombre de usuario.";
        }
        if (vacio(form.getClave())) {
            return "Ingresa una contraseña.";
        }
        if (!form.getClave().equals(form.getClave2())) {
            return "Las contraseñas no coinciden.";
        }
        return null;
    }
}
