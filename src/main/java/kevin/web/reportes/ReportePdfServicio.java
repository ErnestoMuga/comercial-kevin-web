package kevin.web.reportes;

import java.awt.Color;
import java.io.ByteArrayOutputStream;
import java.math.BigDecimal;
import java.sql.Timestamp;
import java.text.DecimalFormat;
import java.text.DecimalFormatSymbols;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Locale;
import java.util.Set;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import com.lowagie.text.Document;
import com.lowagie.text.DocumentException;
import com.lowagie.text.Element;
import com.lowagie.text.Font;
import com.lowagie.text.PageSize;
import com.lowagie.text.Paragraph;
import com.lowagie.text.Phrase;
import com.lowagie.text.Rectangle;
import com.lowagie.text.pdf.BaseFont;
import com.lowagie.text.pdf.PdfContentByte;
import com.lowagie.text.pdf.PdfPCell;
import com.lowagie.text.pdf.PdfPTable;
import com.lowagie.text.pdf.PdfPageEventHelper;
import com.lowagie.text.pdf.PdfTemplate;
import com.lowagie.text.pdf.PdfWriter;

/** Arma el PDF de un reporte a partir de la tabla que devolvio Oracle. */
@Service
public class ReportePdfServicio {

    private static final Color VERDE_OSCURO = new Color(15, 118, 110);
    private static final Color GRIS_CLARO = new Color(241, 245, 249);
    private static final Color GRIS_TEXTO = new Color(71, 85, 105);
    private static final Color ROJO = new Color(254, 202, 202);
    private static final Color AMARILLO = new Color(254, 240, 138);
    private static final Color VERDE = new Color(187, 247, 208);

    private static final Set<String> TOKENS_ROJO = Set.of("ROJO", "ALTO", "URGENTE", "AGOTADO", "INCONSISTENTE",
            "REVISAR", "FALTANTE");
    private static final Set<String> TOKENS_AMARILLO = Set.of("AMARILLO", "MEDIO", "MEDIA", "BAJO", "SOBRANTE",
            "EN RIESGO", "NO SUPERÓ");
    private static final Set<String> TOKENS_VERDE = Set.of("VERDE", "NORMAL", "OK", "CUADRA", "TODO CONCILIADO",
            "SUPERÓ SU RÉCORD", "CAMPEÓN");

    private static final DateTimeFormatter FECHA = DateTimeFormatter.ofPattern("dd/MM/yyyy");
    private static final DateTimeFormatter FECHA_HORA = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm");
    private static final DecimalFormatSymbols SIMBOLOS = DecimalFormatSymbols.getInstance(Locale.US);

    private final String negocioNombre;

    public ReportePdfServicio(@Value("${negocio.nombre:COMERCIAL KEVIN}") String negocioNombre) {
        this.negocioNombre = negocioNombre;
    }

    public byte[] generar(ReporteDef def, TablaReporte tabla, String usuario, LocalDate desde, LocalDate hasta) {
        boolean horizontal = tabla.columnas().size() > 6;
        Document doc = new Document(horizontal ? PageSize.A4.rotate() : PageSize.A4, 30, 30, 36, 44);
        ByteArrayOutputStream salida = new ByteArrayOutputStream();
        try {
            PdfWriter writer = PdfWriter.getInstance(doc, salida);
            writer.setPageEvent(new PiePagina(negocioNombre + "  ·  Reporte " + def.codigo()));
            doc.open();
            encabezado(doc, def, tabla, usuario, desde, hasta);
            if (tabla.filas().isEmpty()) {
                Paragraph vacio = new Paragraph("No hay datos para los filtros elegidos.",
                        fuente(11, Font.ITALIC, GRIS_TEXTO));
                vacio.setSpacingBefore(18);
                doc.add(vacio);
            } else {
                doc.add(tabla(tabla));
                if (tabla.truncada()) {
                    Paragraph aviso = new Paragraph("Se muestran solo las primeras "
                            + ReportePdfRepositorio.MAX_FILAS + " filas. Reduzca el rango de fechas para ver el resto.",
                            fuente(8, Font.ITALIC, GRIS_TEXTO));
                    aviso.setSpacingBefore(6);
                    doc.add(aviso);
                }
            }
            doc.close();
        } catch (DocumentException e) {
            throw new IllegalStateException("No se pudo generar el PDF: " + e.getMessage(), e);
        }
        return salida.toByteArray();
    }

    // ------------------------------------------------------------------ encabezado
    private void encabezado(Document doc, ReporteDef def, TablaReporte tabla, String usuario,
                            LocalDate desde, LocalDate hasta) throws DocumentException {
        Paragraph negocio = new Paragraph(negocioNombre, fuente(10, Font.BOLD, VERDE_OSCURO));
        doc.add(negocio);

        Paragraph titulo = new Paragraph(def.titulo(), fuente(16, Font.BOLD, new Color(15, 23, 42)));
        titulo.setSpacingBefore(2);
        doc.add(titulo);

        Paragraph sub = new Paragraph("Reporte " + def.codigo() + "  ·  " + def.categoria().titulo(),
                fuente(9, Font.NORMAL, GRIS_TEXTO));
        sub.setSpacingBefore(2);
        doc.add(sub);

        Paragraph descripcion = new Paragraph(def.descripcion(), fuente(9, Font.NORMAL, GRIS_TEXTO));
        descripcion.setSpacingBefore(4);
        doc.add(descripcion);

        String periodo;
        if (!def.usaFechas()) {
            periodo = "Período: no usa filtro de fechas";
        } else if (desde == null && hasta == null) {
            periodo = "Período: todo el historial";
        } else {
            periodo = "Período: del " + (desde == null ? "inicio" : desde.format(FECHA))
                    + " al " + (hasta == null ? "hoy" : hasta.format(FECHA));
        }
        String meta = periodo + "   |   Emitido el " + LocalDateTime.now().format(FECHA_HORA)
                + " por " + usuario + "   |   Filas: " + tabla.filas().size();
        Paragraph filtros = new Paragraph(meta, fuente(9, Font.BOLD, new Color(30, 41, 59)));
        filtros.setSpacingBefore(6);
        filtros.setSpacingAfter(10);
        doc.add(filtros);
    }

    // ------------------------------------------------------------------ tabla
    private PdfPTable tabla(TablaReporte t) throws DocumentException {
        int n = t.columnas().size();
        PdfPTable pdf = new PdfPTable(n);
        pdf.setWidthPercentage(100);
        pdf.setWidths(anchos(t));
        pdf.setHeaderRows(1);

        for (String titulo : t.columnas()) {
            PdfPCell c = new PdfPCell(new Phrase(titulo, fuente(8, Font.BOLD, Color.WHITE)));
            c.setBackgroundColor(VERDE_OSCURO);
            c.setHorizontalAlignment(Element.ALIGN_CENTER);
            c.setVerticalAlignment(Element.ALIGN_MIDDLE);
            c.setPadding(4);
            c.setBorderColor(Color.WHITE);
            pdf.addCell(c);
        }

        boolean[] numerica = new boolean[n];
        for (int j = 0; j < n; j++) {
            numerica[j] = esNumerica(t.tipos().get(j));
        }

        int numeroFila = 0;
        for (List<Object> fila : t.filas()) {
            boolean resumen = !fila.isEmpty() && fila.get(0) instanceof String s0
                    && (s0.equals("TOTAL") || s0.equals("RESUMEN"));
            Color fondo = resumen ? new Color(204, 251, 241) : (numeroFila % 2 == 1 ? GRIS_CLARO : Color.WHITE);
            for (int j = 0; j < n; j++) {
                Object v = fila.get(j);
                String texto = formatear(v, t.columnas().get(j));
                Color resaltado = colorEstado(texto);
                PdfPCell c = new PdfPCell(new Phrase(texto,
                        fuente(8, resumen || resaltado != null ? Font.BOLD : Font.NORMAL, new Color(15, 23, 42))));
                c.setBackgroundColor(resaltado != null ? resaltado : fondo);
                c.setPadding(3.5f);
                c.setBorderColor(new Color(226, 232, 240));
                c.setBorderWidth(0.5f);
                if (resaltado != null || v instanceof Timestamp) {
                    c.setHorizontalAlignment(Element.ALIGN_CENTER);
                } else if (numerica[j]) {
                    c.setHorizontalAlignment(Element.ALIGN_RIGHT);
                } else {
                    c.setHorizontalAlignment(Element.ALIGN_LEFT);
                }
                c.setVerticalAlignment(Element.ALIGN_MIDDLE);
                pdf.addCell(c);
            }
            numeroFila++;
        }
        return pdf;
    }

    /** Ancho relativo de cada columna segun el largo de su titulo y de su contenido. */
    private float[] anchos(TablaReporte t) {
        int n = t.columnas().size();
        float[] w = new float[n];
        for (int j = 0; j < n; j++) {
            int max = Math.min(t.columnas().get(j).length(), 14);
            int limite = Math.min(t.filas().size(), 200);
            for (int i = 0; i < limite; i++) {
                String texto = formatear(t.filas().get(i).get(j), t.columnas().get(j));
                max = Math.max(max, Math.min(texto.length(), 45));
            }
            w[j] = Math.max(6, max);
        }
        return w;
    }

    private boolean esNumerica(int tipo) {
        return tipo == java.sql.Types.NUMERIC || tipo == java.sql.Types.DECIMAL || tipo == java.sql.Types.INTEGER
                || tipo == java.sql.Types.BIGINT || tipo == java.sql.Types.DOUBLE || tipo == java.sql.Types.FLOAT
                || tipo == java.sql.Types.SMALLINT || tipo == java.sql.Types.TINYINT || tipo == java.sql.Types.REAL;
    }

    private Color colorEstado(String texto) {
        if (TOKENS_ROJO.contains(texto)) {
            return ROJO;
        }
        if (TOKENS_AMARILLO.contains(texto)) {
            return AMARILLO;
        }
        if (TOKENS_VERDE.contains(texto)) {
            return VERDE;
        }
        return null;
    }

    // ------------------------------------------------------------------ formato de valores
    String formatear(Object valor, String titulo) {
        if (valor == null) {
            return "-";
        }
        if (valor instanceof Timestamp ts) {
            LocalDateTime f = ts.toLocalDateTime();
            return (f.getHour() == 0 && f.getMinute() == 0 && f.getSecond() == 0)
                    ? f.format(FECHA) : f.format(FECHA_HORA);
        }
        if (valor instanceof BigDecimal numero) {
            String t = titulo == null ? "" : titulo;
            String patron;
            if (t.contains("(S/)")) {
                patron = "#,##0.00";
            } else if (t.contains("%")) {
                patron = "#,##0.0#";
            } else if (t.contains("Año") || t.contains("N.º") || t.contains("Puesto") || t.contains("Documento")
                    || t.startsWith("Caja") || t.startsWith("Venta") || t.contains("Código")) {
                patron = "0.###";
            } else {
                patron = "#,##0.###";
            }
            return new DecimalFormat(patron, SIMBOLOS).format(numero);
        }
        String s = valor.toString();
        return s.isBlank() ? "-" : s;
    }

    private static Font fuente(float tam, int estilo, Color color) {
        return new Font(Font.HELVETICA, tam, estilo, color);
    }

    // ------------------------------------------------------------------ pie de pagina: "Pagina X de Y"
    private static class PiePagina extends PdfPageEventHelper {
        private final String texto;
        private PdfTemplate total;
        private BaseFont base;

        PiePagina(String texto) {
            this.texto = texto;
        }

        @Override
        public void onOpenDocument(PdfWriter writer, Document document) {
            total = writer.getDirectContent().createTemplate(30, 12);
            try {
                base = BaseFont.createFont(BaseFont.HELVETICA, BaseFont.WINANSI, false);
            } catch (Exception e) {
                throw new IllegalStateException(e);
            }
        }

        @Override
        public void onEndPage(PdfWriter writer, Document document) {
            PdfContentByte cb = writer.getDirectContent();
            float y = document.bottom() - 20;
            Rectangle pagina = document.getPageSize();
            cb.setColorStroke(new Color(203, 213, 225));
            cb.setLineWidth(0.5f);
            cb.moveTo(document.left(), y + 12);
            cb.lineTo(pagina.getWidth() - document.rightMargin(), y + 12);
            cb.stroke();

            cb.beginText();
            cb.setFontAndSize(base, 8);
            cb.setColorFill(GRIS_TEXTO);
            cb.setTextMatrix(document.left(), y);
            cb.showText(texto);
            cb.endText();

            String parte = "Página " + writer.getPageNumber() + " de ";
            float ancho = base.getWidthPoint(parte, 8);
            float derecha = pagina.getWidth() - document.rightMargin();
            cb.beginText();
            cb.setFontAndSize(base, 8);
            cb.setTextMatrix(derecha - ancho - 14, y);
            cb.showText(parte);
            cb.endText();
            cb.addTemplate(total, derecha - 14, y);
        }

        @Override
        public void onCloseDocument(PdfWriter writer, Document document) {
            total.beginText();
            total.setFontAndSize(base, 8);
            total.setColorFill(GRIS_TEXTO);
            total.setTextMatrix(0, 0);
            total.showText(String.valueOf(writer.getPageNumber() - 1));
            total.endText();
        }
    }
}
