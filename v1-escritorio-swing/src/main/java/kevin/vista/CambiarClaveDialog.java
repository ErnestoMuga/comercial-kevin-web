package kevin.vista;

import java.awt.Component;
import java.awt.GridLayout;
import java.sql.SQLException;

import javax.swing.JLabel;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.JPasswordField;

import kevin.dao.EmpleadoDAO;
import kevin.util.Errores;

/** Permite a cualquier empleado cambiar su propia contraseña. */
public final class CambiarClaveDialog {

    private CambiarClaveDialog() { }

    public static void mostrar(Component padre) {
        JPasswordField actual = new JPasswordField(16);
        JPasswordField nueva = new JPasswordField(16);
        JPasswordField repetir = new JPasswordField(16);

        JPanel form = new JPanel(new GridLayout(0, 2, 6, 6));
        form.add(new JLabel("Contraseña actual:"));
        form.add(actual);
        form.add(new JLabel("Nueva contraseña:"));
        form.add(nueva);
        form.add(new JLabel("Repetir nueva contraseña:"));
        form.add(repetir);

        int r = JOptionPane.showConfirmDialog(padre, form, "Cambiar mi contraseña",
                JOptionPane.OK_CANCEL_OPTION, JOptionPane.PLAIN_MESSAGE);
        if (r != JOptionPane.OK_OPTION) {
            return;
        }

        String claveNueva = new String(nueva.getPassword());
        if (!claveNueva.equals(new String(repetir.getPassword()))) {
            JOptionPane.showMessageDialog(padre, "Las contraseñas nuevas no coinciden.",
                    "Dato inválido", JOptionPane.WARNING_MESSAGE);
            return;
        }
        try {
            EmpleadoDAO.cambiarMiClave(new String(actual.getPassword()), claveNueva);
            JOptionPane.showMessageDialog(padre, "Tu contraseña fue actualizada.",
                    "Listo", JOptionPane.INFORMATION_MESSAGE);
        } catch (SQLException ex) {
            JOptionPane.showMessageDialog(padre, Errores.mensaje(ex), "No se pudo cambiar", JOptionPane.ERROR_MESSAGE);
        }
    }
}
