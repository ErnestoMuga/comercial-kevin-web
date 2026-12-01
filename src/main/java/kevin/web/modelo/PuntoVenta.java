package kevin.web.modelo;

import java.time.LocalDateTime;

/** Un punto de venta (caja registradora) y, si la tiene, su caja abierta. */
public record PuntoVenta(long id, String nombre, String estado, Long idCajaAbierta, String cajero,
                         LocalDateTime apertura) {

    public boolean activo() {
        return "A".equals(estado);
    }

    public boolean cajaAbierta() {
        return idCajaAbierta != null;
    }
}
