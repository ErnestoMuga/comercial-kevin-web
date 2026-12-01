package kevin.vista;

import java.awt.BorderLayout;
import java.awt.FlowLayout;
import java.awt.GridBagConstraints;
import java.awt.GridBagLayout;
import java.awt.Insets;
import java.awt.Window;
import java.sql.SQLException;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JComboBox;
import javax.swing.JComponent;
import javax.swing.JDialog;
import javax.swing.JLabel;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.JTextField;

import kevin.dao.ClienteDAO;
import kevin.modelo.Cliente;
import kevin.util.Errores;

/** Formulario para registrar (original = null) o editar un cliente. */
@SuppressWarnings("serial")
public class ClienteDialog extends JDialog {

    private final Cliente original;
    private boolean guardado = false;

    private final JComboBox<String> cboTipo = new JComboBox<>(new String[] {"DNI", "RUC", "CE"});
    private final JTextField txtNumero = new JTextField(24);
    private final JTextField txtNombre = new JTextField(24);
    private final JTextField txtTelefono = new JTextField(24);
    private final JTextField txtDireccion = new JTextField(24);
    private final JLabel lblAyuda = new JLabel(" ");

    public ClienteDialog(Window propietario, Cliente original) {
        super(propietario, original == null ? "Nuevo cliente" : "Editar cliente",
                ModalityType.APPLICATION_MODAL);
        this.original = original;

        construirFormulario();
        if (original != null) {
            cargarDatos();
        }
        actualizarAyuda();
        pack();
        setResizable(false);
        setLocationRelativeTo(propietario);
    }

    public boolean guardado() {
        return guardado;
    }

    /** Rellena el tipo y el numero de documento (se usa desde la pantalla de ventas). */
    public void precargar(String tipoDocumento, String numeroDocumento) {
        cboTipo.setSelectedItem(tipoDocumento);
        txtNumero.setText(numeroDocumento);
        actualizarAyuda();
        txtNombre.requestFocus();
    }

    private void construirFormulario() {
        JPanel form = new JPanel(new GridBagLayout());
        form.setBorder(BorderFactory.createEmptyBorder(16, 20, 8, 20));

        fila(form, 0, "Tipo de documento:", cboTipo);
        fila(form, 1, "N.° de documento:", txtNumero);
        fila(form, 2, "Nombre / Razón social:", txtNombre);
        fila(form, 3, "Teléfono:", txtTelefono);
        fila(form, 4, "Dirección:", txtDireccion);

        GridBagConstraints g = new GridBagConstraints();
        g.gridx = 0; g.gridy = 5; g.gridwidth = 2;
        g.insets = new Insets(8, 6, 0, 6);
        g.anchor = GridBagConstraints.WEST;
        form.add(lblAyuda, g);

        cboTipo.addActionListener(e -> actualizarAyuda());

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

    private void actualizarAyuda() {
        if (original != null) {
            lblAyuda.setText("El tipo y el número de documento no se pueden cambiar.");
            return;
        }
        lblAyuda.setText(switch ((String) cboTipo.getSelectedItem()) {
            case "DNI" -> "DNI: 8 dígitos.";
            case "RUC" -> "RUC: 11 dígitos (empieza con 10, 15, 17 o 20).";
            default -> "Carné de extranjería: 9 a 12 letras o números.";
        });
    }

    private void cargarDatos() {
        cboTipo.setSelectedItem(original.tipoDocumento());
        cboTipo.setEnabled(false);
        txtNumero.setText(original.numeroDocumento());
        txtNumero.setEnabled(false);
        txtNombre.setText(original.nombre());
        txtTelefono.setText(original.telefono());
        txtDireccion.setText(original.direccion());
    }

    private void guardar() {
        String numero = txtNumero.getText().trim();
        String nombre = txtNombre.getText().trim();

        if (original == null && numero.isEmpty()) {
            aviso("Ingresa el número de documento.", txtNumero);
            return;
        }
        if (nombre.isEmpty()) {
            aviso("Ingresa el nombre o la razón social.", txtNombre);
            return;
        }

        try {
            if (original == null) {
                ClienteDAO.insertar((String) cboTipo.getSelectedItem(), numero, nombre,
                        txtTelefono.getText(), txtDireccion.getText());
            } else {
                ClienteDAO.actualizar(original.id(), nombre, txtTelefono.getText(), txtDireccion.getText());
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
