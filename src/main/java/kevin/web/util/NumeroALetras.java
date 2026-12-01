package kevin.web.util;

import java.math.BigDecimal;
import java.math.RoundingMode;

/** Convierte un monto a letras para el comprobante: 129.50 -> "CIENTO VEINTINUEVE CON 50/100 SOLES". */
public final class NumeroALetras {

    private static final String[] UNIDADES = {
        "CERO", "UNO", "DOS", "TRES", "CUATRO", "CINCO", "SEIS", "SIETE", "OCHO", "NUEVE", "DIEZ",
        "ONCE", "DOCE", "TRECE", "CATORCE", "QUINCE", "DIECISÉIS", "DIECISIETE", "DIECIOCHO", "DIECINUEVE",
        "VEINTE", "VEINTIUNO", "VEINTIDÓS", "VEINTITRÉS", "VEINTICUATRO", "VEINTICINCO", "VEINTISÉIS",
        "VEINTISIETE", "VEINTIOCHO", "VEINTINUEVE"};
    private static final String[] DECENAS = {"", "", "", "TREINTA", "CUARENTA", "CINCUENTA", "SESENTA", "SETENTA", "OCHENTA", "NOVENTA"};
    private static final String[] CENTENAS = {"", "CIENTO", "DOSCIENTOS", "TRESCIENTOS", "CUATROCIENTOS", "QUINIENTOS",
        "SEISCIENTOS", "SETECIENTOS", "OCHOCIENTOS", "NOVECIENTOS"};

    private NumeroALetras() { }

    public static String soles(BigDecimal monto) {
        BigDecimal m = monto.setScale(2, RoundingMode.HALF_UP);
        long entero = m.toBigInteger().longValue();
        int centimos = m.remainder(BigDecimal.ONE).movePointRight(2).abs().intValue();
        return convertir(entero) + " CON " + String.format("%02d", centimos) + "/100 SOLES";
    }

    static String convertir(long n) {
        if (n == 0) {
            return "CERO";
        }
        StringBuilder sb = new StringBuilder();
        long millones = n / 1_000_000;
        long resto = n % 1_000_000;
        if (millones > 0) {
            sb.append(millones == 1 ? "UN MILLÓN" : apocope(menorMillon(millones)) + " MILLONES");
        }
        if (resto > 0) {
            if (sb.length() > 0) {
                sb.append(' ');
            }
            sb.append(menorMillon(resto));
        }
        return sb.toString();
    }

    /** 1 a 999 999. */
    private static String menorMillon(long n) {
        long miles = n / 1000;
        long resto = n % 1000;
        StringBuilder sb = new StringBuilder();
        if (miles > 0) {
            sb.append(miles == 1 ? "MIL" : apocope(centenas((int) miles)) + " MIL");
        }
        if (resto > 0) {
            if (sb.length() > 0) {
                sb.append(' ');
            }
            sb.append(centenas((int) resto));
        }
        return sb.toString();
    }

    /** 1 a 999. */
    private static String centenas(int n) {
        if (n == 100) {
            return "CIEN";
        }
        StringBuilder sb = new StringBuilder();
        int c = n / 100;
        int r = n % 100;
        if (c > 0) {
            sb.append(CENTENAS[c]);
        }
        if (r > 0) {
            if (sb.length() > 0) {
                sb.append(' ');
            }
            if (r < 30) {
                sb.append(UNIDADES[r]);
            } else {
                sb.append(DECENAS[r / 10]);
                if (r % 10 > 0) {
                    sb.append(" Y ").append(UNIDADES[r % 10]);
                }
            }
        }
        return sb.toString();
    }

    /** "VEINTIUNO MIL" -> "VEINTIÚN MIL", "UNO MIL" no se usa; "TREINTA Y UNO" -> "TREINTA Y UN". */
    private static String apocope(String texto) {
        if (texto.endsWith("VEINTIUNO")) {
            return texto.substring(0, texto.length() - 9) + "VEINTIÚN";
        }
        if (texto.endsWith("UNO")) {
            return texto.substring(0, texto.length() - 3) + "UN";
        }
        return texto;
    }
}
