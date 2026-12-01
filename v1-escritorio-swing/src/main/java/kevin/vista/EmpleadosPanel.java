package kevin.vista;

import java.awt.BorderLayout;
import java.awt.Color;
import java.awt.Component;
import java.awt.FlowLayout;
import java.awt.GridLayout;
import java.awt.event.MouseAdapter;
import java.awt.event.MouseEvent;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.List;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JCheckBox;
import javax.swing.JComboBox;
import javax.swing.JLabel;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.JPasswordField;
import javax.swing.JScrollPane;
import javax.swing.JTable;
import javax.swing.JTextField;
import javax.swing.ListSelectionModel;
import javax.swing.SwingConstants;
import javax.swing.SwingUtilities;
import javax.swing.table.AbstractTableModel;
import javax.swing.table.DefaultTableCellRenderer;

import kevin.dao.EmpleadoDAO;
import kevin.modelo.EmpleadoDetalle;
import kevin.util.Errores;
import kevin.util.Sesion;

/** Administracion de empleados (solo ADMIN). */
@SuppressWarnings("serial")
public class EmpleadosPanel extends JPanel {

    private final JTextField txtBuscar = new JTextField(20);
    private final JComboBox<String> cboRol = new JComboBox<>(new String[] {"Todos", "Administrador", "Vendedor"});
    private final JCheckBox chkActivos = new JCheckBox("Solo activos", true);
    private final JButton btnBuscar = new JButton("Buscar");

    private final EmpleadoTableModel modelo = new EmpleadoTableModel();
    private final JTable tabla = new JTable(modelo);

    private final JButton btnNuevo = new JButton("Nuevo");
    private final JButton btnEditar = new JButton("Editar");
    private final JButton btnEstado = new JButton("Desactivar");
    private final JButton btnClave = new JButton("Restablecer contraseña");
    private final JLabel lblResumen = new JLabel(" ", SwingConstants.RIGHT);

    public EmpleadosPanel() {
        setLayout(new BorderLayout(8, 8));
        setBorder(BorderFactory.createEmptyBorder(12, 12, 12, 12));

        JPanel filtros = new JPanel(new FlowLayout(FlowLayout.LEFT, 8, 0));
        filtros.add(new JLabel("Buscar (nombre, DNI o usuario):"));
        filtros.add(txtBuscar);
        filtros.add(new JLabel("Rol:"));
        filtros.add(cboRol);
        filtros.add(chkActivos);
        filtros.add(btnBuscar);
        add(filtros, BorderLayout.NORTH);

        tabla.setRowHeight(26);
        tabla.setSelectionMode(ListSelectionModel.SINGLE_SELECTION);
        tabla.getTableHeader().setReorderingAllowed(false);
        tabla.setDefaultRenderer(Object.class, new FilaRenderer());
        int[] anchos = {90, 260, 130, 120, 110, 80};
        for (int i = 0; i < anchos.length; i++) {
            tabla.getColumnModel().getColumn(i).setPreferredWidth(anchos[i]);
        }
        add(new JScrollPane(tabla), BorderLayout.CENTER);

        JPanel acciones = new JPanel(new FlowLayout(FlowLayout.LEFT, 8, 0));
        acciones.add(btnNuevo);
        acciones.add(btnEditar);
        acciones.add(btnEstado);
        acciones.add(btnClave);
        JPanel sur = new JPanel(new BorderLayout());
        sur.add(acciones, BorderLayout.WEST);
        sur.add(lblResumen, BorderLayout.EAST);
        add(sur, BorderLayout.SOUTH);

        btnBuscar.addActionListener(e -> buscar());
        txtBuscar.addActionListener(e -> buscar());
        cboRol.addActionListener(e -> buscar());
        chkActivos.addActionListener(e -> buscar());
        btnNuevo.addActionListener(e -> nuevo());
        btnEditar.addActionListener(e -> editar());
        btnEstado.addActionListener(e -> cambiarEstado());
        btnClave.addActionListener(e -> restablecerClave());
        tabla.getSelectionModel().addListSelectionListener(e -> actualizarBotones());
        tabla.addMouseListener(new MouseAdapter() {
            @Override
            public void mouseClicked(MouseEvent e) {
                if (e.getClickCount() == 2) {
                    editar();
                }
            }
        });

        buscar();
    }

    private void buscar() {
        String rol = switch (cboRol.getSelectedIndex()) {
            case 1 -> "ADMIN";
            case 2 -> "VENDEDOR";
            default -> null;
        };
        try {
            modelo.setDatos(EmpleadoDAO.listar(txtBuscar.getText().trim(), rol, chkActivos.isSelected()));
            lblResumen.setText(modelo.getRowCount() + " empleado(s)");
            actualizarBotones();
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private EmpleadoDetalle seleccionado() {
        int fila = tabla.getSelectedRow();
        return fila < 0 ? null : modelo.get(fila);
    }

    private boolean esYo(EmpleadoDetalle e) {
        return e != null && e.id() == Sesion.actual().id();
    }

    private void actualizarBotones() {
        EmpleadoDetalle e = seleccionado();
        btnEditar.setEnabled(e != null);
        btnClave.setEnabled(e != null);
        // No se puede desactivar la propia cuenta
        btnEstado.setEnabled(e != null && !esYo(e));
        btnEstado.setText(e != null && !e.activo() ? "Activar" : "Desactivar");
    }

    private void nuevo() {
        EmpleadoDialog dialogo = new EmpleadoDialog(SwingUtilities.getWindowAncestor(this), null);
        dialogo.setVisible(true);
        if (dialogo.guardado()) {
            buscar();
        }
    }

    private void editar() {
        EmpleadoDetalle e = seleccionado();
        if (e == null) {
            return;
        }
        EmpleadoDialog dialogo = new EmpleadoDialog(SwingUtilities.getWindowAncestor(this), e);
        dialogo.setVisible(true);
        if (dialogo.guardado()) {
            buscar();
        }
    }

    private void cambiarEstado() {
        EmpleadoDetalle e = seleccionado();
        if (e == null) {
            return;
        }
        int r = JOptionPane.showConfirmDialog(this,
                "¿Deseas " + (e.activo() ? "desactivar" : "activar") + " a " + e.nombreCompleto() + "?"
                        + (e.activo() ? "\nYa no podrá iniciar sesión." : ""),
                "Confirmar", JOptionPane.YES_NO_OPTION);
        if (r != JOptionPane.YES_OPTION) {
            return;
        }
        try {
            EmpleadoDAO.cambiarEstado(e.id(), e.activo() ? "I" : "A");
            buscar();
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private void restablecerClave() {
        EmpleadoDetalle e = seleccionado();
        if (e == null) {
            return;
        }
        JPasswordField clave = new JPasswordField(16);
        JPasswordField clave2 = new JPasswordField(16);
        JPanel form = new JPanel(new GridLayout(0, 2, 6, 6));
        form.add(new JLabel("Empleado:"));
        form.add(new JLabel(e.nombreCompleto() + " (" + e.usuario() + ")"));
        form.add(new JLabel("Nueva contraseña:"));
        form.add(clave);
        form.add(new JLabel("Repetir contraseña:"));
        form.add(clave2);

        int r = JOptionPane.showConfirmDialog(this, form, "Restablecer contraseña",
                JOptionPane.OK_CANCEL_OPTION, JOptionPane.PLAIN_MESSAGE);
        if (r != JOptionPane.OK_OPTION) {
            return;
        }
        String nueva = new String(clave.getPassword());
        if (!nueva.equals(new String(clave2.getPassword()))) {
            JOptionPane.showMessageDialog(this, "Las contraseñas no coinciden.",
                    "Dato inválido", JOptionPane.WARNING_MESSAGE);
            return;
        }
        try {
            EmpleadoDAO.restablecerClave(e.id(), nueva);
            JOptionPane.showMessageDialog(this, "Contraseña actualizada para " + e.nombreCompleto() + ".",
                    "Listo", JOptionPane.INFORMATION_MESSAGE);
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private void mostrarError(SQLException ex) {
        JOptionPane.showMessageDialog(this, Errores.mensaje(ex), "Error", JOptionPane.ERROR_MESSAGE);
    }

    @SuppressWarnings("serial")
    private static class EmpleadoTableModel extends AbstractTableModel {

        private static final String[] COLUMNAS = {"DNI", "Nombre completo", "Usuario", "Rol", "Teléfono", "Estado"};
        private List<EmpleadoDetalle> datos = new ArrayList<>();

        void setDatos(List<EmpleadoDetalle> nuevos) {
            datos = nuevos;
            fireTableDataChanged();
        }

        EmpleadoDetalle get(int fila) {
            return datos.get(fila);
        }

        @Override
        public int getRowCount() {
            return datos.size();
        }

        @Override
        public int getColumnCount() {
            return COLUMNAS.length;
        }

        @Override
        public String getColumnName(int col) {
            return COLUMNAS[col];
        }

        @Override
        public Object getValueAt(int fila, int col) {
            EmpleadoDetalle e = datos.get(fila);
            return switch (col) {
                case 0 -> e.dni();
                case 1 -> e.nombreCompleto();
                case 2 -> e.usuario();
                case 3 -> e.esAdmin() ? "Administrador" : "Vendedor";
                case 4 -> e.telefono();
                default -> e.activo() ? "Activo" : "Inactivo";
            };
        }
    }

    @SuppressWarnings("serial")
    private class FilaRenderer extends DefaultTableCellRenderer {
        @Override
        public Component getTableCellRendererComponent(JTable t, Object valor, boolean seleccionada,
                boolean foco, int fila, int col) {
            Component c = super.getTableCellRendererComponent(t, valor, seleccionada, foco, fila, col);
            if (!seleccionada) {
                c.setForeground(modelo.get(fila).activo() ? t.getForeground() : Color.GRAY);
            }
            return c;
        }
    }
}
