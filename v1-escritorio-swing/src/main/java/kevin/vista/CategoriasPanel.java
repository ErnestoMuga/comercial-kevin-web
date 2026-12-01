package kevin.vista;

import java.awt.BorderLayout;
import java.awt.Color;
import java.awt.Component;
import java.awt.FlowLayout;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.List;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JCheckBox;
import javax.swing.JLabel;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.JScrollPane;
import javax.swing.JTable;
import javax.swing.JTextField;
import javax.swing.ListSelectionModel;
import javax.swing.SwingConstants;
import javax.swing.table.AbstractTableModel;
import javax.swing.table.DefaultTableCellRenderer;

import kevin.dao.CategoriaDAO;
import kevin.modelo.Categoria;
import kevin.util.Errores;

@SuppressWarnings("serial")
public class CategoriasPanel extends JPanel {

    private final JTextField txtBuscar = new JTextField(20);
    private final JCheckBox chkActivos = new JCheckBox("Solo activas", true);
    private final JButton btnBuscar = new JButton("Buscar");

    private final CategoriaTableModel modelo = new CategoriaTableModel();
    private final JTable tabla = new JTable(modelo);

    private final JButton btnNuevo = new JButton("Nueva");
    private final JButton btnEditar = new JButton("Editar");
    private final JButton btnEstado = new JButton("Desactivar");
    private final JLabel lblResumen = new JLabel(" ", SwingConstants.RIGHT);

    public CategoriasPanel() {
        setLayout(new BorderLayout(8, 8));
        setBorder(BorderFactory.createEmptyBorder(12, 12, 12, 12));

        JPanel filtros = new JPanel(new FlowLayout(FlowLayout.LEFT, 8, 0));
        filtros.add(new JLabel("Buscar:"));
        filtros.add(txtBuscar);
        filtros.add(chkActivos);
        filtros.add(btnBuscar);
        add(filtros, BorderLayout.NORTH);

        tabla.setRowHeight(26);
        tabla.setSelectionMode(ListSelectionModel.SINGLE_SELECTION);
        tabla.getTableHeader().setReorderingAllowed(false);
        tabla.setDefaultRenderer(Object.class, new FilaRenderer());
        add(new JScrollPane(tabla), BorderLayout.CENTER);

        JPanel acciones = new JPanel(new FlowLayout(FlowLayout.LEFT, 8, 0));
        acciones.add(btnNuevo);
        acciones.add(btnEditar);
        acciones.add(btnEstado);
        JPanel sur = new JPanel(new BorderLayout());
        sur.add(acciones, BorderLayout.WEST);
        sur.add(lblResumen, BorderLayout.EAST);
        add(sur, BorderLayout.SOUTH);

        btnBuscar.addActionListener(e -> buscar());
        txtBuscar.addActionListener(e -> buscar());
        chkActivos.addActionListener(e -> buscar());
        btnNuevo.addActionListener(e -> nueva());
        btnEditar.addActionListener(e -> editar());
        btnEstado.addActionListener(e -> cambiarEstado());
        tabla.getSelectionModel().addListSelectionListener(e -> actualizarBotones());

        buscar();
    }

    private void buscar() {
        try {
            modelo.setDatos(CategoriaDAO.listar(txtBuscar.getText().trim(), chkActivos.isSelected()));
            lblResumen.setText(modelo.getRowCount() + " categoría(s)");
            actualizarBotones();
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private Categoria seleccionada() {
        int fila = tabla.getSelectedRow();
        return fila < 0 ? null : modelo.get(fila);
    }

    private void actualizarBotones() {
        Categoria c = seleccionada();
        btnEditar.setEnabled(c != null);
        btnEstado.setEnabled(c != null);
        btnEstado.setText(c != null && !"A".equals(c.estado()) ? "Activar" : "Desactivar");
    }

    private void nueva() {
        String nombre = JOptionPane.showInputDialog(this, "Nombre de la categoría:",
                "Nueva categoría", JOptionPane.PLAIN_MESSAGE);
        if (nombre == null) {
            return;
        }
        try {
            CategoriaDAO.insertar(nombre);
            buscar();
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private void editar() {
        Categoria c = seleccionada();
        if (c == null) {
            return;
        }
        Object nombre = JOptionPane.showInputDialog(this, "Nombre de la categoría:",
                "Editar categoría", JOptionPane.PLAIN_MESSAGE, null, null, c.nombre());
        if (nombre == null) {
            return;
        }
        try {
            CategoriaDAO.actualizar(c.id(), nombre.toString());
            buscar();
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private void cambiarEstado() {
        Categoria c = seleccionada();
        if (c == null) {
            return;
        }
        boolean activa = "A".equals(c.estado());
        int r = JOptionPane.showConfirmDialog(this,
                "¿Deseas " + (activa ? "desactivar" : "activar") + " la categoría \"" + c.nombre() + "\"?",
                "Confirmar", JOptionPane.YES_NO_OPTION);
        if (r != JOptionPane.YES_OPTION) {
            return;
        }
        try {
            CategoriaDAO.cambiarEstado(c.id(), activa ? "I" : "A");
            buscar();
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private void mostrarError(SQLException ex) {
        JOptionPane.showMessageDialog(this, Errores.mensaje(ex), "Error", JOptionPane.ERROR_MESSAGE);
    }

    @SuppressWarnings("serial")
    private static class CategoriaTableModel extends AbstractTableModel {

        private static final String[] COLUMNAS = {"Categoría", "Productos activos", "Estado"};
        private List<Categoria> datos = new ArrayList<>();

        void setDatos(List<Categoria> nuevos) {
            datos = nuevos;
            fireTableDataChanged();
        }

        Categoria get(int fila) {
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
            Categoria c = datos.get(fila);
            return switch (col) {
                case 0 -> c.nombre();
                case 1 -> String.valueOf(c.productosActivos());
                default -> "A".equals(c.estado()) ? "Activa" : "Inactiva";
            };
        }
    }

    @SuppressWarnings("serial")
    private class FilaRenderer extends DefaultTableCellRenderer {
        @Override
        public Component getTableCellRendererComponent(JTable t, Object valor, boolean seleccionada,
                boolean foco, int fila, int col) {
            Component c = super.getTableCellRendererComponent(t, valor, seleccionada, foco, fila, col);
            setHorizontalAlignment(col == 1 ? SwingConstants.RIGHT : SwingConstants.LEFT);
            if (!seleccionada) {
                c.setForeground("A".equals(modelo.get(fila).estado()) ? t.getForeground() : Color.GRAY);
            }
            return c;
        }
    }
}
