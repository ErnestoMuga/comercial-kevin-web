package kevin.web.controlador;

import java.math.BigDecimal;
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

import kevin.web.modelo.Categoria;
import kevin.web.modelo.Producto;
import kevin.web.repositorio.CategoriaRepositorio;
import kevin.web.repositorio.ProductoRepositorio;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;
import kevin.web.util.Formato;

/**
 * Modulo de productos. Consultar lo puede hacer cualquier empleado; crear, editar,
 * activar/desactivar e ingresar stock requieren ser ADMIN (se valida aqui con Spring Security
 * y otra vez dentro de Oracle).
 */
@Controller
@RequestMapping("/productos")
public class ProductoController {

    private final ProductoRepositorio productos;
    private final CategoriaRepositorio categorias;
    private final Errores errores;

    public ProductoController(ProductoRepositorio productos, CategoriaRepositorio categorias, Errores errores) {
        this.productos = productos;
        this.categorias = categorias;
        this.errores = errores;
    }

    // ------------------------------------------------------------------
    // Lista
    // ------------------------------------------------------------------

    @GetMapping
    public String listar(@RequestParam(defaultValue = "") String q,
                         @RequestParam(required = false) Long categoria,
                         @RequestParam(defaultValue = "activos") String estado,
                         Model modelo) {
        boolean soloActivos = !"todos".equals(estado);
        String texto = q.isBlank() ? null : q.trim();

        try {
            List<Producto> lista = productos.listar(texto, categoria, soloActivos);
            modelo.addAttribute("productos", lista);
            modelo.addAttribute("bajoStock", lista.stream().filter(p -> p.activo() && p.bajoStock()).count());
            modelo.addAttribute("categorias", categorias.listar(true));
        } catch (DataAccessException e) {
            modelo.addAttribute("productos", List.<Producto>of());
            modelo.addAttribute("bajoStock", 0L);
            modelo.addAttribute("categorias", List.<Categoria>of());
            modelo.addAttribute("error", errores.mensaje(e));
        }

        modelo.addAttribute("q", q);
        modelo.addAttribute("categoriaSel", categoria);
        modelo.addAttribute("estado", estado);
        return "productos/lista";
    }

    // ------------------------------------------------------------------
    // Crear
    // ------------------------------------------------------------------

    @GetMapping("/nuevo")
    public String nuevo(Model modelo) {
        return formulario(modelo, new ProductoForm(), false);
    }

    @PostMapping
    public String crear(@ModelAttribute("form") ProductoForm form,
                        @AuthenticationPrincipal UsuarioSistema usuario,
                        Model modelo, RedirectAttributes redireccion) {
        BigDecimal precio = Formato.aDecimal(form.getPrecio());
        BigDecimal stockMinimo = Formato.aDecimal(form.getStockMinimo());

        String problema = validar(form, precio, stockMinimo, true);
        if (problema != null) {
            modelo.addAttribute("error", problema);
            return formulario(modelo, form, false);
        }

        try {
            productos.insertar(usuario.id(), form.getCodigo(), form.getNombre(), form.getIdCategoria(),
                    form.getUnidad(), precio, stockMinimo);
            redireccion.addFlashAttribute("ok", "Producto \"" + form.getNombre().trim()
                    + "\" creado. Su stock inicial es 0: registra un ingreso de stock.");
            return "redirect:/productos";
        } catch (DataAccessException e) {
            modelo.addAttribute("error", errores.mensaje(e));
            return formulario(modelo, form, false);
        }
    }

    // ------------------------------------------------------------------
    // Editar
    // ------------------------------------------------------------------

    @GetMapping("/{id}/editar")
    public String editar(@PathVariable long id, Model modelo, RedirectAttributes redireccion) {
        try {
            Optional<Producto> producto = productos.obtener(id);
            if (producto.isEmpty()) {
                redireccion.addFlashAttribute("error", "El producto no existe.");
                return "redirect:/productos";
            }
            return formulario(modelo, ProductoForm.de(producto.get()), true);
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
            return "redirect:/productos";
        }
    }

    @PostMapping("/{id}")
    public String actualizar(@PathVariable long id,
                             @ModelAttribute("form") ProductoForm form,
                             @AuthenticationPrincipal UsuarioSistema usuario,
                             Model modelo, RedirectAttributes redireccion) {
        form.setId(id);
        BigDecimal precio = Formato.aDecimal(form.getPrecio());
        BigDecimal stockMinimo = Formato.aDecimal(form.getStockMinimo());

        String problema = validar(form, precio, stockMinimo, false);
        if (problema != null) {
            modelo.addAttribute("error", problema);
            return formulario(modelo, form, true);
        }

        try {
            productos.actualizar(usuario.id(), id, form.getNombre(), form.getIdCategoria(), precio, stockMinimo);
            redireccion.addFlashAttribute("ok", "Producto actualizado.");
            return "redirect:/productos";
        } catch (DataAccessException e) {
            modelo.addAttribute("error", errores.mensaje(e));
            return formulario(modelo, form, true);
        }
    }

    // ------------------------------------------------------------------
    // Activar / desactivar e ingreso de stock
    // ------------------------------------------------------------------

    @PostMapping("/{id}/estado")
    public String cambiarEstado(@PathVariable long id, @RequestParam String estado,
                                @AuthenticationPrincipal UsuarioSistema usuario,
                                RedirectAttributes redireccion) {
        try {
            productos.cambiarEstado(usuario.id(), id, estado);
            redireccion.addFlashAttribute("ok", "I".equals(estado) ? "Producto desactivado." : "Producto activado.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/productos";
    }

    @PostMapping("/ingreso")
    public String ingreso(@RequestParam long id, @RequestParam String cantidad,
                          @RequestParam(required = false) String observacion,
                          @AuthenticationPrincipal UsuarioSistema usuario,
                          RedirectAttributes redireccion) {
        BigDecimal cant = Formato.aDecimal(cantidad);
        if (cant == null) {
            redireccion.addFlashAttribute("error", "Ingresa una cantidad válida.");
            return "redirect:/productos";
        }
        try {
            productos.registrarIngreso(usuario.id(), id, cant, observacion);
            redireccion.addFlashAttribute("ok", "Ingreso de stock registrado.");
        } catch (DataAccessException e) {
            redireccion.addFlashAttribute("error", errores.mensaje(e));
        }
        return "redirect:/productos";
    }

    // ------------------------------------------------------------------
    // Apoyo
    // ------------------------------------------------------------------

    private String formulario(Model modelo, ProductoForm form, boolean edicion) {
        modelo.addAttribute("form", form);
        modelo.addAttribute("edicion", edicion);
        try {
            modelo.addAttribute("categorias", categorias.listar(true));
        } catch (DataAccessException e) {
            modelo.addAttribute("categorias", List.<Categoria>of());
            modelo.addAttribute("error", errores.mensaje(e));
        }
        return "productos/form";
    }

    /** Validaciones rapidas de formulario; las reglas de negocio las valida Oracle. */
    private String validar(ProductoForm form, BigDecimal precio, BigDecimal stockMinimo, boolean nuevo) {
        if (nuevo && (form.getCodigo() == null || form.getCodigo().isBlank())) {
            return "Ingresa el código del producto.";
        }
        if (form.getNombre() == null || form.getNombre().isBlank()) {
            return "Ingresa el nombre del producto.";
        }
        if (form.getIdCategoria() == null) {
            return "Selecciona una categoría.";
        }
        if (precio == null) {
            return "Ingresa un precio válido (ejemplo: 4.50).";
        }
        if (stockMinimo == null) {
            return "Ingresa un stock mínimo válido (puede ser 0).";
        }
        return null;
    }
}
