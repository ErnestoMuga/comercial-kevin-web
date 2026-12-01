package kevin.web.reportes;

/** Las cuatro categorias de reportes del sistema. */
public enum CategoriaReporte {
    BASICO("Básicos", "B", "Consultas simples de una sola tabla con funciones de Oracle."),
    ESPECIFICO("Específicos", "E", "Consultas de varias tablas con lógica propia (rankings, comparativos, cruces)."),
    COMPLEJO("Complejos", "K", "Programas PL/SQL: procedimientos, funciones, cursores, colecciones y excepciones."),
    CONTROL("De control", "C", "Nacen de disparadores (triggers) que registran los hechos importantes del negocio.");

    private final String titulo;
    private final String letra;
    private final String descripcion;

    CategoriaReporte(String titulo, String letra, String descripcion) {
        this.titulo = titulo;
        this.letra = letra;
        this.descripcion = descripcion;
    }

    public String titulo() {
        return titulo;
    }

    public String letra() {
        return letra;
    }

    public String descripcion() {
        return descripcion;
    }
}
