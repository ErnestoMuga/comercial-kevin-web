package kevin.web.controlador;

import kevin.web.modelo.Cliente;

/** Datos del formulario de cliente. */
public class ClienteForm {

    private Long id;
    private String tipoDocumento = "DNI";
    private String numeroDocumento;
    private String nombre;
    private String telefono;
    private String direccion;

    public static ClienteForm de(Cliente c) {
        ClienteForm f = new ClienteForm();
        f.id = c.id();
        f.tipoDocumento = c.tipoDocumento();
        f.numeroDocumento = c.numeroDocumento();
        f.nombre = c.nombre();
        f.telefono = c.telefono();
        f.direccion = c.direccion();
        return f;
    }

    public Long getId() {
        return id;
    }

    public void setId(Long id) {
        this.id = id;
    }

    public String getTipoDocumento() {
        return tipoDocumento;
    }

    public void setTipoDocumento(String tipoDocumento) {
        this.tipoDocumento = tipoDocumento;
    }

    public String getNumeroDocumento() {
        return numeroDocumento;
    }

    public void setNumeroDocumento(String numeroDocumento) {
        this.numeroDocumento = numeroDocumento;
    }

    public String getNombre() {
        return nombre;
    }

    public void setNombre(String nombre) {
        this.nombre = nombre;
    }

    public String getTelefono() {
        return telefono;
    }

    public void setTelefono(String telefono) {
        this.telefono = telefono;
    }

    public String getDireccion() {
        return direccion;
    }

    public void setDireccion(String direccion) {
        this.direccion = direccion;
    }
}
