package kevin.web.controlador;

import kevin.web.modelo.EmpleadoDetalle;

/** Datos del formulario de empleado. Las claves solo se usan al crear. */
public class EmpleadoForm {

    private Long id;
    private String dni;
    private String nombres;
    private String apellidos;
    private String telefono;
    private String usuario;
    private String rol = "VENDEDOR";
    private String clave;
    private String clave2;

    public static EmpleadoForm de(EmpleadoDetalle e) {
        EmpleadoForm f = new EmpleadoForm();
        f.id = e.id();
        f.dni = e.dni();
        f.nombres = e.nombres();
        f.apellidos = e.apellidos();
        f.telefono = e.telefono();
        f.usuario = e.usuario();
        f.rol = e.rol();
        return f;
    }

    public Long getId() {
        return id;
    }

    public void setId(Long id) {
        this.id = id;
    }

    public String getDni() {
        return dni;
    }

    public void setDni(String dni) {
        this.dni = dni;
    }

    public String getNombres() {
        return nombres;
    }

    public void setNombres(String nombres) {
        this.nombres = nombres;
    }

    public String getApellidos() {
        return apellidos;
    }

    public void setApellidos(String apellidos) {
        this.apellidos = apellidos;
    }

    public String getTelefono() {
        return telefono;
    }

    public void setTelefono(String telefono) {
        this.telefono = telefono;
    }

    public String getUsuario() {
        return usuario;
    }

    public void setUsuario(String usuario) {
        this.usuario = usuario;
    }

    public String getRol() {
        return rol;
    }

    public void setRol(String rol) {
        this.rol = rol;
    }

    public String getClave() {
        return clave;
    }

    public void setClave(String clave) {
        this.clave = clave;
    }

    public String getClave2() {
        return clave2;
    }

    public void setClave2(String clave2) {
        this.clave2 = clave2;
    }
}
