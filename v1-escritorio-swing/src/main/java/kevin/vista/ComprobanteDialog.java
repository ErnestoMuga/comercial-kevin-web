package kevin.vista;

import java.awt.BorderLayout;
import java.awt.Component;
import java.awt.FlowLayout;
import java.awt.Font;
import java.awt.Toolkit;
import java.awt.Window;
import java.awt.datatransfer.StringSelection;
import java.sql.SQLException;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JDialog;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.JScrollPane;
import javax.swing.JTextArea;
import javax.swing.SwingUtilities;

import kevin.dao.VentaDAO;
import kevin.util.Errores;

/** Muestra el comprobante de una venta. El texto lo genera Oracle (PKG_VENTA.TICKET). */
@SuppressWarnings("serial")
public class ComprobanteDialog extends JDialog {

    private ComprobanteDialog(Window propietario, String texto) {
        super(propietario, "Comprobante", ModalityType.APPLICATION_MODAL);

        JTextArea area = new JTextArea(texto);
        area.setEditable(false);
        area.setFont(new Font(Font.MONOSPACED, Font.PLAIN, 13));
        area.setBorder(BorderFactory.createEmptyBorder(12, 14, 12, 14));
        area.setRows(Math.min(32, texto.split("\n").length + 1));
        area.setColumns(46);

        JButton btnCopiar = new JButton("Copiar");
        btnCopiar.addActionListener(e ->
                Toolkit.getDefaultToolkit().getSystemClipboard().setContents(new StringSelection(texto), null));
        JButton btnCerrar = new JButton("Cerrar");
        btnCerrar.addActionListener(e -> dispose());

        JPanel botones = new JPanel(new FlowLayout(FlowLayout.RIGHT, 8, 8));
        botones.add(btnCopiar);
        botones.add(btnCerrar);

        setLayout(new BorderLayout());
        add(new JScrollPane(area), BorderLayout.CENTER);
        add(botones, BorderLayout.SOUTH);
        getRootPane().setDefaultButton(btnCerrar);
        pack();
        setLocationRelativeTo(propietario);
    }

    /** Pide el ticket a Oracle y lo muestra. */
    public static void abrir(Component padre, long idVenta) {
        try {
            String texto = VentaDAO.ticket(idVenta);
            new ComprobanteDialog(SwingUtilities.getWindowAncestor(padre), texto).setVisible(true);
        } catch (SQLException ex) {
            JOptionPane.showMessageDialog(padre, Errores.mensaje(ex), "Error", JOptionPane.ERROR_MESSAGE);
        }
    }
}
