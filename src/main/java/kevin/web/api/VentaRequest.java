package kevin.web.api;

import java.math.BigDecimal;
import java.util.List;

/** Venta que envia la pantalla React. Los precios NO viajan: Oracle usa los de la tabla. */
public record VentaRequest(long idCliente, String tipoComprobante, String medioPago,
                           BigDecimal montoRecibido, List<ItemVentaDto> items) { }
