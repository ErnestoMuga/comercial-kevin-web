package kevin.vista;

import java.awt.BorderLayout;
import java.awt.FlowLayout;
import java.awt.GridBagConstraints;
import java.awt.GridBagLayout;
import java.awt.Insets;
import java.awt.Window;
import java.sql.SQLException;
import java.util.Locale;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JComboBox;
import javax.swing.JComponent;
import javax.swing.JDialog;
import javax.swing.JLabel;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.JPasswordField;
import javax.swing.JTextField;

import kevin.dao.EmpleadoDAO;
import kevin.modelo.EmpleadoDetalle;
import kevin.util.Errores;
import kevin.util.Sesion;

/** Formulario para crear (original = null) o editar un empleado. */
@SuppressWarnings("serial")
public class EmpleadoDialog extends JDialog {

    private static final String[] ROLES = {"VENDEDOR", "ADMIN"};

    private final EmpleadoDetalle original;
    private boolean guardado = false;

    private final JTextField txtDni = new JTextField(24);
    private final JTextField txtNombres = new JTextField(24);
    private final JTextField txtApellidos = new JTextField(24);
    private final JTextField txtTelefono = new JTextField(24);
    private final JTextField txtUsuario = new JTextField(24);
    private final JComboBox<String> cboRol = new JComboBox<>(new String[] {"Vendedor", "Administrador"});
    private final JPasswordField txtClave = new JPasswordField(24);
    private final JPasswordField txtClave2 = new JPasswordField(24);

    public EmpleadoDialog(Window propietario, EmpleadoDetalle original) {
        super(propietario, original == null ? "Nuevo empleado" : "Editar empleado",
                ModalityType.APPLICATION_MODAL);
        this.original = original;

        construirFormulario();
        if (original != null) {
            cargarDatos();
        }
        pack();
        setResizable(false);
        setLocationRelativeTo(propietario);
    }

    public boolean guardado() {
        return guardado;
    }

    private void construirFormulario() {
        JPanel form = new JPanel(new GridBagLayout());
        form.setBorder(BorderFactory.createEmptyBorder(16, 20, 8, 20));

        int y = 0;
        fila(form, y++, "DNI:", txtDni);
        fila(form, y++, "Nombres:", txtNombres);
        fila(form, y++, "Apellidos:", txtApellidos);
        fila(form, y++, "Teléfono:", txtTelefono);
        fila(form, y++, "Usuario:", txtUsuario);
        fila(form, y++, "Rol:", cboRol);
        if (original == null) {
            fila(form, y++, "Contraseña:", txtClave);
            fila(form, y++, "Repetir contraseña:", txtClave2);
        }

        String ayuda;
        if (original == null) {
            ayuda = "<html>Usuario: 4 a 30 caracteres (letras sin tilde, números, punto o guion bajo).<br>"
                  + "Contraseña: mínimo 6 caracteres.</html>";
        } else if (original.id() == Sesion.actual().id()) {
            ayuda = "<html>El DNI y el usuario no se pueden cambiar.<br>"
                  + "No puedes cambiar tu propio rol.</html>";
        } else {
            ayuda = "<html>El DNI y el usuario no se pueden cambiar.<br>"
                  + "Para cambiar la contraseña usa \"Restablecer contraseña\".</html>";
        }
        GridBagConstraints g = new GridBagConstraints();
        g.gridx = 0; g.gridy = y; g.gridwidth = 2;
        g.insets = new Insets(8, 6, 0, 6);
        g.anchor = GridBagConstraints.WEST;
        form.add(new JLabel(ayuda), g);

        JButton btnGuardar = new JButton("Guardar");
        JButton btnCancelar = new JButton("Cancelar");
        btnGuardar.addActionListener(e -> guardar());
        btnCancelar.addActionListener(e -> dispose());
        JPanel botones = new JPanel(new FlowLayout(FlowLayout.RIGHT, 8, 8));
        botones.setBorder(BorderFactory.createEmptyBorder(0, 12, 8, 12));
        botones.add(btnCancelar);
        botones.add(btnGuardar);

        setLayout(new BorderLayout());
        add(form, BorderLayout.CENTER);
        add(botones, BorderLayout.SOUTH);
        getRootPane().setDefaultButton(btnGuardar);
    }

    private void fila(JPanel panel, int y, String etiqueta, JComponent campo) {
        GridBagConstraints g = new GridBagConstraints();
        g.gridy = y;
        g.insets = new Insets(5, 6, 5, 6);
        g.anchor = GridBagConstraints.WEST;
        g.gridx = 0;
        panel.add(new JLabel(etiqueta), g);
        g.gridx = 1;
        g.fill = GridBagConstraints.HORIZONTAL;
        g.weightx = 1;
        panel.add(campo, g);
    }

    private void cargarDatos() {
        txtDni.setText(original.dni());
        txtDni.setEnabled(false);
        txtNombres.setText(original.nombres());
        txtApellidos.setText(original.apellidos());
        txtTelefono.setText(original.telefono());
        txtUsuario.setText(original.usuario());
        txtUsuario.setEnabled(false);
        cboRol.setSelectedIndex(original.esAdmin() ? 1 : 0);
        // Un administrador no puede cambiar su propio rol
        cboRol.setEnabled(original.id() != Sesion.actual().id());
    }

    private void guardar() {
        String nombres = txtNombres.getText().trim();
        String apellidos = txtApellidos.getText().trim();
        String rol = ROLES[cboRol.getSelectedIndex()];

        if (original == null && txtDni.getText().trim().isEmpty()) {
            aviso("Ingresa el DNI del empleado.", txtDni);
            return;
        }
        if (nombres.isEmpty()) {
            aviso("Ingresa los nombres.", txtNombres);
            return;
        }
        if (apellidos.isEmpty()) {
            aviso("Ingresa los apellidos.", txtApellidos);
            return;
        }
        if (original == null) {
            if (txtUsuario.getText().trim().isEmpty()) {
                aviso("Ingresa el nombre de usuario.", txtUsuario);
                return;
            }
            String clave = new String(txtClave.getPassword());
            String clave2 = new String(txtClave2.getPassword());
            if (!clave.equals(clave2)) {
                aviso("Las contraseñas no coinciden.", txtClave2);
                return;
            }
        }

        try {
            if (original == null) {
                EmpleadoDAO.insertar(txtDni.getText().trim(), nombres, apellidos, txtTelefono.getText(),
                        txtUsuario.getText().trim().toLowerCase(Locale.ROOT),
                        new String(txtClave.getPassword()), rol);
            } else {
                EmpleadoDAO.actualizar(original.id(), nombres, apellidos, txtTelefono.getText(), rol);
            }
            guardado = true;
            dispose();
        } catch (SQLException ex) {
            JOptionPane.showMessageDialog(this, Errores.mensaje(ex),
                    "No se pudo guardar", JOptionPane.ERROR_MESSAGE);
        }
    }

    private void aviso(String mensaje, JComponent campo) {
        JOptionPane.showMessageDialog(this, mensaje, "Dato inválido", JOptionPane.WARNING_MESSAGE);
        campo.requestFocus();
    }
}
