package kevin.web.api;

import java.util.List;
import java.util.Map;

import org.springframework.dao.DataAccessException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.SessionAttribute;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestController;

import kevin.web.modelo.Cliente;
import kevin.web.modelo.Producto;
import kevin.web.modelo.CajaAbierta;
import kevin.web.repositorio.CajaRepositorio;
import kevin.web.repositorio.ClienteRepositorio;
import kevin.web.repositorio.ProductoRepositorio;
import kevin.web.repositorio.VentaRepositorio;
import kevin.web.seguridad.PuntoVentaSesion;
import kevin.web.seguridad.UsuarioSistema;
import kevin.web.util.Errores;

/**
 * Servicios JSON que usa la pantalla React de "Nueva venta".
 * La logica sigue en Oracle; aqui solo se traduce JSON a llamadas de PKG_VENTA.
 */
@RestController
@RequestMapping("/api")
public class VentaApiController {

    private final ProductoRepositorio productos;
    private final ClienteRepositorio clientes;
    private final VentaRepositorio ventas;
    private final CajaRepositorio cajas;

    public VentaApiController(ProductoRepositorio productos, ClienteRepositorio clientes, VentaRepositorio ventas,
                              CajaRepositorio cajas) {
        this.productos = productos;
        this.clientes = clientes;
        this.ventas = ventas;
        this.cajas = cajas;
    }

    /** Productos activos, con filtro opcional por codigo o nombre. */
    @GetMapping("/productos")
    public List<Producto> productos(@RequestParam(defaultValue = "") String q) {
        return productos.listar(q.isBlank() ? null : q.trim(), null, true);
    }

    /** Busca un cliente por su documento exacto. 404 si no existe, 409 si esta inactivo. */
    @GetMapping("/clientes/documento")
    public ResponseEntity<?> cliente(@RequestParam String tipo, @RequestParam String numero) {
        return clientes.porDocumento(tipo, numero)
                .<ResponseEntity<?>>map(c -> c.activo()
                        ? ResponseEntity.ok(c)
                        : ResponseEntity.status(HttpStatus.CONFLICT)
                            .body(Map.of("mensaje", "El cliente está inactivo. Pide a un administrador que lo active.")))
                .orElseGet(() -> ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(Map.of("mensaje", "No existe un cliente con ese documento.")));
    }

    /** Registra un cliente nuevo sin salir de la pantalla de venta. */
    @PostMapping("/clientes")
    public Cliente crearCliente(@RequestBody ClienteRequest c, @AuthenticationPrincipal UsuarioSistema usuario) {
        clientes.insertar(usuario.id(), c.tipo(), c.numero(), c.nombre(), c.telefono(), c.direccion());
        return clientes.porDocumento(c.tipo(), c.numero()).orElseThrow();
    }

    /** Registra la venta completa en una sola transaccion y devuelve el ticket armado por Oracle. */
    @PostMapping("/ventas")
    public VentaResultado registrar(@RequestBody VentaRequest venta, @AuthenticationPrincipal UsuarioSistema usuario,
                                    @SessionAttribute(PuntoVentaSesion.ATRIBUTO) PuntoVentaSesion pv) {
        if (venta.items() == null || venta.items().isEmpty()) {
            throw new IllegalArgumentException("Agrega al menos un producto a la venta.");
        }
        // Sin caja abierta en este punto de venta no se puede vender
        CajaAbierta caja = cajas.abiertaDe(usuario.id(), pv.id())
                .orElseThrow(() -> new IllegalArgumentException(
                        "Para vender debes abrir tu caja. Ve a \"Mi caja\"."));
        return ventas.registrar(usuario.id(), caja.id(), venta);
    }

    /** Errores de la API: siempre JSON {"mensaje": "..."} con el texto que dio Oracle. */
    @RestControllerAdvice(assignableTypes = VentaApiController.class)
    public static class Errores400 {

        private final Errores errores;

        public Errores400(Errores errores) {
            this.errores = errores;
        }

        @ExceptionHandler(DataAccessException.class)
        public ResponseEntity<Map<String, String>> datos(DataAccessException e) {
            return ResponseEntity.badRequest().body(Map.of("mensaje", errores.mensaje(e)));
        }

        @ExceptionHandler(IllegalArgumentException.class)
        public ResponseEntity<Map<String, String>> argumento(IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(Map.of("mensaje", e.getMessage()));
        }
    }
}
