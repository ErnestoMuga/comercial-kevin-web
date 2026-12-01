package kevin.vista;

import java.awt.BorderLayout;
import java.awt.Color;
import java.awt.Component;
import java.awt.FlowLayout;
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
import javax.swing.JScrollPane;
import javax.swing.JTable;
import javax.swing.JTextField;
import javax.swing.ListSelectionModel;
import javax.swing.SwingConstants;
import javax.swing.SwingUtilities;
import javax.swing.table.AbstractTableModel;
import javax.swing.table.DefaultTableCellRenderer;

import kevin.dao.ClienteDAO;
import kevin.modelo.Cliente;
import kevin.util.Errores;
import kevin.util.Sesion;

@SuppressWarnings("serial")
public class ClientesPanel extends JPanel {

    private final JTextField txtBuscar = new JTextField(20);
    private final JComboBox<String> cboTipo = new JComboBox<>(new String[] {"Todos", "DNI", "RUC", "CE"});
    private final JCheckBox chkActivos = new JCheckBox("Solo activos", true);
    private final JButton btnBuscar = new JButton("Buscar");

    private final ClienteTableModel modelo = new ClienteTableModel();
    private final JTable tabla = new JTable(modelo);

    private final JButton btnNuevo = new JButton("Nuevo");
    private final JButton btnEditar = new JButton("Editar");
    private final JButton btnEstado = new JButton("Desactivar");
    private final JLabel lblResumen = new JLabel(" ", SwingConstants.RIGHT);

    public ClientesPanel() {
        setLayout(new BorderLayout(8, 8));
        setBorder(BorderFactory.createEmptyBorder(12, 12, 12, 12));

        JPanel filtros = new JPanel(new FlowLayout(FlowLayout.LEFT, 8, 0));
        filtros.add(new JLabel("Buscar (nombre o documento):"));
        filtros.add(txtBuscar);
        filtros.add(new JLabel("Tipo:"));
        filtros.add(cboTipo);
        filtros.add(chkActivos);
        filtros.add(btnBuscar);
        add(filtros, BorderLayout.NORTH);

        tabla.setRowHeight(26);
        tabla.setSelectionMode(ListSelectionModel.SINGLE_SELECTION);
        tabla.getTableHeader().setReorderingAllowed(false);
        tabla.setDefaultRenderer(Object.class, new FilaRenderer());
        int[] anchos = {60, 120, 280, 110, 280, 80};
        for (int i = 0; i < anchos.length; i++) {
            tabla.getColumnModel().getColumn(i).setPreferredWidth(anchos[i]);
        }
        add(new JScrollPane(tabla), BorderLayout.CENTER);

        JPanel acciones = new JPanel(new FlowLayout(FlowLayout.LEFT, 8, 0));
        acciones.add(btnNuevo);
        acciones.add(btnEditar);
        // Solo el administrador puede activar o desactivar clientes
        if (Sesion.esAdmin()) {
            acciones.add(btnEstado);
        }
        JPanel sur = new JPanel(new BorderLayout());
        sur.add(acciones, BorderLayout.WEST);
        sur.add(lblResumen, BorderLayout.EAST);
        add(sur, BorderLayout.SOUTH);

        btnBuscar.addActionListener(e -> buscar());
        txtBuscar.addActionListener(e -> buscar());
        cboTipo.addActionListener(e -> buscar());
        chkActivos.addActionListener(e -> buscar());
        btnNuevo.addActionListener(e -> nuevo());
        btnEditar.addActionListener(e -> editar());
        btnEstado.addActionListener(e -> cambiarEstado());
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
        String tipo = "Todos".equals(cboTipo.getSelectedItem()) ? null : (String) cboTipo.getSelectedItem();
        try {
            modelo.setDatos(ClienteDAO.listar(txtBuscar.getText().trim(), tipo, chkActivos.isSelected()));
            lblResumen.setText(modelo.getRowCount() + " cliente(s)");
            actualizarBotones();
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private Cliente seleccionado() {
        int fila = tabla.getSelectedRow();
        return fila < 0 ? null : modelo.get(fila);
    }

    private void actualizarBotones() {
        Cliente c = seleccionado();
        btnEditar.setEnabled(c != null);
        btnEstado.setEnabled(c != null);
        btnEstado.setText(c != null && !c.activo() ? "Activar" : "Desactivar");
    }

    private void nuevo() {
        ClienteDialog dialogo = new ClienteDialog(SwingUtilities.getWindowAncestor(this), null);
        dialogo.setVisible(true);
        if (dialogo.guardado()) {
            buscar();
        }
    }

    private void editar() {
        Cliente c = seleccionado();
        if (c == null) {
            return;
        }
        ClienteDialog dialogo = new ClienteDialog(SwingUtilities.getWindowAncestor(this), c);
        dialogo.setVisible(true);
        if (dialogo.guardado()) {
            buscar();
        }
    }

    private void cambiarEstado() {
        Cliente c = seleccionado();
        if (c == null) {
            return;
        }
        int r = JOptionPane.showConfirmDialog(this,
                "¿Deseas " + (c.activo() ? "desactivar" : "activar") + " al cliente \"" + c.nombre() + "\"?",
                "Confirmar", JOptionPane.YES_NO_OPTION);
        if (r != JOptionPane.YES_OPTION) {
            return;
        }
        try {
            ClienteDAO.cambiarEstado(c.id(), c.activo() ? "I" : "A");
            buscar();
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private void mostrarError(SQLException ex) {
        JOptionPane.showMessageDialog(this, Errores.mensaje(ex), "Error", JOptionPane.ERROR_MESSAGE);
    }

    @SuppressWarnings("serial")
    private static class ClienteTableModel extends AbstractTableModel {

        private static final String[] COLUMNAS = {
            "Tipo", "N.° documento", "Nombre / Razón social", "Teléfono", "Dirección", "Estado"
        };
        private List<Cliente> datos = new ArrayList<>();

        void setDatos(List<Cliente> nuevos) {
            datos = nuevos;
            fireTableDataChanged();
        }

        Cliente get(int fila) {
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
            Cliente c = datos.get(fila);
            return switch (col) {
                case 0 -> c.tipoDocumento();
                case 1 -> c.numeroDocumento();
                case 2 -> c.nombre();
                case 3 -> c.telefono();
                case 4 -> c.direccion();
                default -> c.activo() ? "Activo" : "Inactivo";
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
