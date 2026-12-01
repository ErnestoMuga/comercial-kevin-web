package kevin.web.modelo;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/** Barrido diario de una caja: lo que se retiro para dejar solo el fondo fijo. */
public record RetiroDia(long id, LocalDateTime fecha, String puntoVenta, BigDecimal saldoAntes,
                        BigDecimal retiro, BigDecimal reposicion, BigDecimal fondoDejado, String origen) {

    public boolean automatico() {
        return "AUTOMATICO".equals(origen);
    }
}
