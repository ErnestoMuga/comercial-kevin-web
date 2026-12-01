package kevin.vista;

import java.awt.Color;
import java.awt.Font;
import java.awt.GridBagConstraints;
import java.awt.GridBagLayout;
import java.awt.Insets;
import java.sql.SQLException;
import java.util.Locale;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JFrame;
import javax.swing.JLabel;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.JPasswordField;
import javax.swing.JTextField;
import javax.swing.SwingConstants;

import kevin.dao.SeguridadDAO;
import kevin.modelo.Empleado;
import kevin.util.Configuracion;
import kevin.util.Errores;
import kevin.util.Sesion;

@SuppressWarnings("serial")
public class LoginFrame extends JFrame {

    private final JTextField txtUsuario = new JTextField(18);
    private final JPasswordField txtClave = new JPasswordField(18);
    private final JButton btnIngresar = new JButton("Ingresar");

    public LoginFrame() {
        super("Comercial Kevin - Iniciar sesión");
        setDefaultCloseOperation(EXIT_ON_CLOSE);

        JPanel panel = new JPanel(new GridBagLayout());
        panel.setBorder(BorderFactory.createEmptyBorder(24, 36, 24, 36));
        GridBagConstraints g = new GridBagConstraints();
        g.insets = new Insets(6, 6, 6, 6);
        g.fill = GridBagConstraints.HORIZONTAL;

        JLabel titulo = new JLabel("Comercial Kevin", SwingConstants.CENTER);
        titulo.setFont(titulo.getFont().deriveFont(Font.BOLD, 26f));
        g.gridx = 0; g.gridy = 0; g.gridwidth = 2;
        panel.add(titulo, g);

        JLabel subtitulo = new JLabel("Sistema de ventas", SwingConstants.CENTER);
        g.gridy = 1;
        panel.add(subtitulo, g);

        g.gridwidth = 1;
        g.gridy = 2; g.gridx = 0;
        panel.add(new JLabel("Usuario:"), g);
        g.gridx = 1;
        panel.add(txtUsuario, g);

        g.gridy = 3; g.gridx = 0;
        panel.add(new JLabel("Contraseña:"), g);
        g.gridx = 1;
        panel.add(txtClave, g);

        g.gridy = 4; g.gridx = 0; g.gridwidth = 2;
        g.insets = new Insets(16, 6, 6, 6);
        panel.add(btnIngresar, g);

        JLabel lblServidor = new JLabel(
                Configuracion.cargada() ? "Servidor: " + Configuracion.servidor()
                                        : "config.properties no encontrado",
                SwingConstants.CENTER);
        lblServidor.setForeground(Color.GRAY);
        lblServidor.setFont(lblServidor.getFont().deriveFont(11f));
        g.gridy = 5; g.insets = new Insets(10, 6, 0, 6);
        panel.add(lblServidor, g);

        setContentPane(panel);
        getRootPane().setDefaultButton(btnIngresar);
        btnIngresar.addActionListener(e -> ingresar());

        pack();
        setResizable(false);
        setLocationRelativeTo(null);
    }

    private void ingresar() {
        String usuario = txtUsuario.getText().trim().toLowerCase(Locale.ROOT);
        String clave = new String(txtClave.getPassword());

        if (usuario.isEmpty() || clave.isEmpty()) {
            JOptionPane.showMessageDialog(this, "Ingresa tu usuario y contraseña.",
                    "Datos incompletos", JOptionPane.WARNING_MESSAGE);
            return;
        }

        try {
            Empleado empleado = SeguridadDAO.login(usuario, clave);
            Sesion.iniciar(empleado);
            new PrincipalFrame().setVisible(true);
            dispose();
        } catch (SQLException ex) {
            JOptionPane.showMessageDialog(this, Errores.mensaje(ex),
                    "No se pudo iniciar sesión", JOptionPane.ERROR_MESSAGE);
            txtClave.setText("");
            txtClave.requestFocus();
        }
    }
}
