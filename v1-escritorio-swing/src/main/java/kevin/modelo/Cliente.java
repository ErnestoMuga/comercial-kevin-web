package kevin.modelo;

public record Cliente(long id, String tipoDocumento, String numeroDocumento, String nombre,
                      String telefono, String direccion, String estado) {

    public boolean activo() {
        return "A".equals(estado);
    }

    @Override
    public String toString() {
        return tipoDocumento + " " + numeroDocumento + " - " + nombre;
    }
}
