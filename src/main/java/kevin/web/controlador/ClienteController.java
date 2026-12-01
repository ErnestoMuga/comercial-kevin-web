package kevin.web.controlador;

import java.util.List;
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

import kevin.web.modelo.Cliente;
import kevin.web.repositorio.ClienteRepositorio;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;

/**
 * Modulo de clientes. Cualquier empleado puede consultar, registrar y editar clientes
 * (el vendedor los necesita al vender); activar o desactivar es solo del ADMIN.
 */
@Controller
@RequestMapping("/clientes")
public class ClienteController {

    private final ClienteRepositorio clientes;
    private final Errores errores;

    public ClienteController(ClienteRepositorio clientes, Errores errores) {
        this.clientes = clientes;
        this.errores = errores;
    }

    @GetMapping
    public String listar(@RequestParam(defaultValue = "") String q,
                         @RequestParam(defaultValue = "") String tipo,
                         @RequestParam(defaultValue = "activos") String estado,
                         Model modelo) {
        try {
            modelo.addAttribute("clientes", clientes.listar(q.isBlank() ? null : q.trim(),
                    tipo.isBlank() ? null : tipo, !"todos".equals(estado)));
        } catch (DataAccessException e) {
            modelo.addAttribute("clientes", List.<Cliente>of());
            modelo.addAttribute("error", errores.mensaje(e));
        }
        modelo.addAttribute("q", q);
        modelo.addAttribute("tipo", tipo);
        modelo.addAttribute("estado", estado);
        return "clientes/lista";
    }

    @GetMapping("/nuevo")
    public String nuevo(Model modelo) {
        return formulario(modelo, new ClienteForm(), false);
    }

    @PostMapping
    public String crear(@ModelAttribute("form") ClienteForm form, @AuthenticationPrincipal UsuarioSistema usuario,
                        Model modelo, RedirectAttributes redireccion) {
        String problema = validar(form, true);
        if (problema != null) {
            modelo.addAttribute("error", problema);
            return formulario(modelo, form, false);
        }
        try {
            clientes.insertar(usuario.id(), form.getTipoDocumento(), form.getNumeroDocumento(),
                    form.getNombre(), form.getTelefono(), form.getDireccion());
            redireccion.addFlashAttribute("ok", "Cliente registrado.");
            return "redirect:/clientes";
        } catch (DataAccessException e) {
            modelo.addAttribute("error", errores.mensaje(e));
            return formulario(modelo, form, false);
        }
    }

    /** Se busca por documento (tipo + numero): Oracle no tiene una consulta por id para clientes. */
    @GetMapping("/editar")
    public String editar(@RequestParam String tipo, @RequestParam String numero,
                         Model modelo, RedirectAttributes redireccion) {
        try {
            Optional<Cliente> cliente = clientes.porDocumento(tipo, numero);
            if (cliente.isEmpty()) {
                redireccion.addFlashAttribute("error", "El cliente no existe.");
                return "redirect:/clientes";
            }
            return formulario(modelo, ClienteForm.de(cliente.get()), true);
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
            return "redirect:/clientes";
        }
    }

    @PostMapping("/{id}")
    public String actualizar(@PathVariable long id, @ModelAttribute("form") ClienteForm form,
                             @AuthenticationPrincipal UsuarioSistema usuario,
                             Model modelo, RedirectAttributes redireccion) {
        form.setId(id);
        String problema = validar(form, false);
        if (problema != null) {
            modelo.addAttribute("error", problema);
            return formulario(modelo, form, true);
        }
        try {
            clientes.actualizar(usuario.id(), id, form.getNombre(), form.getTelefono(), form.getDireccion());
            redireccion.addFlashAttribute("ok", "Cliente actualizado.");
            return "redirect:/clientes";
        } catch (DataAccessException e) {
            modelo.addAttribute("error", errores.mensaje(e));
            return formulario(modelo, form, true);
        }
    }

    @PostMapping("/{id}/estado")
    public String cambiarEstado(@PathVariable long id, @RequestParam String estado,
                                @AuthenticationPrincipal UsuarioSistema usuario, RedirectAttributes redireccion) {
        try {
            clientes.cambiarEstado(usuario.id(), id, estado);
            redireccion.addFlashAttribute("ok", "I".equals(estado) ? "Cliente desactivado." : "Cliente activado.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/clientes";
    }

    private String formulario(Model modelo, ClienteForm form, boolean edicion) {
        modelo.addAttribute("form", form);
        modelo.addAttribute("edicion", edicion);
        return "clientes/form";
    }

    /** Validaciones rapidas; Oracle valida el formato del documento y las demas reglas. */
    private String validar(ClienteForm form, boolean nuevo) {
        if (nuevo && (form.getNumeroDocumento() == null || form.getNumeroDocumento().isBlank())) {
            return "Ingresa el número de documento.";
        }
        if (form.getNombre() == null || form.getNombre().isBlank()) {
            return "Ingresa el nombre o la razón social.";
        }
        return null;
    }
}
