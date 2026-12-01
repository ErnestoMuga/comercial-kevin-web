package kevin.web.modelo;

import java.math.BigDecimal;
import java.math.RoundingMode;

public record TotalMedioPago(String medio, int ventas, BigDecimal total) {

    public String texto() {
        return switch (medio) {
            case "EFECTIVO" -> "Efectivo";
            case "TARJETA" -> "Tarjeta";
            case "YAPE_PLIN" -> "Yape / Plin";
            case "TRANSFERENCIA" -> "Transferencia";
            default -> medio;
        };
    }

    /** Porcentaje (con un decimal) que representa este medio sobre el total vendido. */
    public String porcentaje(BigDecimal totalGeneral) {
        if (totalGeneral == null || totalGeneral.signum() <= 0) {
            return "0%";
        }
        return total.multiply(BigDecimal.valueOf(100)).divide(totalGeneral, 1, RoundingMode.HALF_UP) + "%";
    }
}
