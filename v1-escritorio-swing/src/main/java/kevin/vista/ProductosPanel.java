package kevin.vista;

import java.awt.BorderLayout;
import java.awt.Color;
import java.awt.Component;
import java.awt.FlowLayout;
import java.awt.GridLayout;
import java.awt.event.MouseAdapter;
import java.awt.event.MouseEvent;
import java.math.BigDecimal;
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

import kevin.dao.CategoriaDAO;
import kevin.dao.ProductoDAO;
import kevin.modelo.Categoria;
import kevin.modelo.Producto;
import kevin.util.Errores;
import kevin.util.Formato;
import kevin.util.Sesion;

@SuppressWarnings("serial")
public class ProductosPanel extends JPanel {

    private final JTextField txtBuscar = new JTextField(20);
    private final JComboBox<Categoria> cboCategoria = new JComboBox<>();
    private final JCheckBox chkActivos = new JCheckBox("Solo activos", true);
    private final JButton btnBuscar = new JButton("Buscar");

    private final ProductoTableModel modelo = new ProductoTableModel();
    private final JTable tabla = new JTable(modelo);

    private final JButton btnNuevo = new JButton("Nuevo");
    private final JButton btnEditar = new JButton("Editar");
    private final JButton btnEstado = new JButton("Desactivar");
    private final JButton btnIngreso = new JButton("Ingreso de stock");
    private final JLabel lblResumen = new JLabel(" ", SwingConstants.RIGHT);
    private boolean cargando = false;

    public ProductosPanel() {
        setLayout(new BorderLayout(8, 8));
        setBorder(BorderFactory.createEmptyBorder(12, 12, 12, 12));

        // --- Filtros ---
        JPanel filtros = new JPanel(new FlowLayout(FlowLayout.LEFT, 8, 0));
        filtros.add(new JLabel("Buscar:"));
        filtros.add(txtBuscar);
        filtros.add(new JLabel("Categoría:"));
        filtros.add(cboCategoria);
        filtros.add(chkActivos);
        filtros.add(btnBuscar);
        add(filtros, BorderLayout.NORTH);

        // --- Tabla ---
        tabla.setRowHeight(26);
        tabla.setSelectionMode(ListSelectionModel.SINGLE_SELECTION);
        tabla.getTableHeader().setReorderingAllowed(false);
        tabla.setDefaultRenderer(Object.class, new FilaRenderer());
        int[] anchos = {90, 260, 140, 110, 90, 80, 90, 80};
        for (int i = 0; i < anchos.length; i++) {
            tabla.getColumnModel().getColumn(i).setPreferredWidth(anchos[i]);
        }
        add(new JScrollPane(tabla), BorderLayout.CENTER);

        // --- Botones ---
        JPanel acciones = new JPanel(new FlowLayout(FlowLayout.LEFT, 8, 0));
        acciones.add(btnNuevo);
        acciones.add(btnEditar);
        acciones.add(btnEstado);
        acciones.add(btnIngreso);
        JPanel sur = new JPanel(new BorderLayout());
        sur.add(acciones, BorderLayout.WEST);
        sur.add(lblResumen, BorderLayout.EAST);
        add(sur, BorderLayout.SOUTH);

        // Solo el administrador modifica el catalogo
        boolean admin = Sesion.esAdmin();
        acciones.setVisible(admin);

        // --- Eventos ---
        btnBuscar.addActionListener(e -> buscar());
        txtBuscar.addActionListener(e -> buscar());
        chkActivos.addActionListener(e -> buscar());
        btnNuevo.addActionListener(e -> nuevo());
        btnEditar.addActionListener(e -> editar());
        btnEstado.addActionListener(e -> cambiarEstado());
        btnIngreso.addActionListener(e -> ingresarStock());
        tabla.getSelectionModel().addListSelectionListener(e -> actualizarBotones());
        tabla.addMouseListener(new MouseAdapter() {
            @Override
            public void mouseClicked(MouseEvent e) {
                if (e.getClickCount() == 2 && Sesion.esAdmin()) {
                    editar();
                }
            }
        });

        cargarCategorias();
        cboCategoria.addActionListener(e -> {
            if (!cargando) {
                buscar();
            }
        });
        buscar();
    }

    // ------------------------------------------------------------------
    // Carga de datos
    // ------------------------------------------------------------------

    /** Vuelve a leer las categorias y los productos (se usa al volver a esta pestana). */
    public void recargar() {
        cargarCategorias();
        buscar();
    }

    private void cargarCategorias() {
        Categoria anterior = (Categoria) cboCategoria.getSelectedItem();
        cargando = true;
        try {
            cboCategoria.removeAllItems();
            cboCategoria.addItem(Categoria.TODAS);
            for (Categoria c : CategoriaDAO.listar(null, true)) {
                cboCategoria.addItem(c);
            }
            if (anterior != null) {
                for (int i = 0; i < cboCategoria.getItemCount(); i++) {
                    if (cboCategoria.getItemAt(i).id() == anterior.id()) {
                        cboCategoria.setSelectedIndex(i);
                        break;
                    }
                }
            }
        } catch (SQLException ex) {
            mostrarError(ex);
        } finally {
            cargando = false;
        }
    }

    private void buscar() {
        Categoria cat = (Categoria) cboCategoria.getSelectedItem();
        Long idCategoria = (cat == null || cat.id() == 0) ? null : cat.id();
        try {
            modelo.setDatos(ProductoDAO.listar(txtBuscar.getText().trim(), idCategoria,
                    chkActivos.isSelected()));
            actualizarResumen();
            actualizarBotones();
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private void actualizarResumen() {
        int total = modelo.getRowCount();
        long bajos = modelo.contarBajoStock();
        lblResumen.setText(total + " producto(s)  |  " + bajos + " con stock bajo (en rojo)");
    }

    private Producto seleccionado() {
        int fila = tabla.getSelectedRow();
        return fila < 0 ? null : modelo.get(fila);
    }

    private void actualizarBotones() {
        Producto p = seleccionado();
        btnEditar.setEnabled(p != null);
        btnEstado.setEnabled(p != null);
        btnEstado.setText(p != null && !p.activo() ? "Activar" : "Desactivar");
        btnIngreso.setEnabled(p != null && p.activo());
    }

    // ------------------------------------------------------------------
    // Acciones
    // ------------------------------------------------------------------

    private void nuevo() {
        ProductoDialog dialogo = new ProductoDialog(SwingUtilities.getWindowAncestor(this), null);
        dialogo.setVisible(true);
        if (dialogo.guardado()) {
            buscar();
        }
    }

    private void editar() {
        Producto p = seleccionado();
        if (p == null) {
            avisoSeleccion();
            return;
        }
        ProductoDialog dialogo = new ProductoDialog(SwingUtilities.getWindowAncestor(this), p);
        dialogo.setVisible(true);
        if (dialogo.guardado()) {
            buscar();
        }
    }

    private void cambiarEstado() {
        Producto p = seleccionado();
        if (p == null) {
            avisoSeleccion();
            return;
        }
        String accion = p.activo() ? "desactivar" : "activar";
        int r = JOptionPane.showConfirmDialog(this,
                "¿Deseas " + accion + " el producto \"" + p.nombre() + "\"?",
                "Confirmar", JOptionPane.YES_NO_OPTION);
        if (r != JOptionPane.YES_OPTION) {
            return;
        }
        try {
            ProductoDAO.cambiarEstado(p.id(), p.activo() ? "I" : "A");
            buscar();
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private void ingresarStock() {
        Producto p = seleccionado();
        if (p == null) {
            avisoSeleccion();
            return;
        }
        JTextField txtCantidad = new JTextField(10);
        JTextField txtObservacion = new JTextField(20);
        JPanel form = new JPanel(new GridLayout(0, 2, 6, 6));
        form.add(new JLabel("Producto:"));
        form.add(new JLabel(p.nombre()));
        form.add(new JLabel("Cantidad (" + (p.porPeso() ? "kg" : "unidades") + "):"));
        form.add(txtCantidad);
        form.add(new JLabel("Observación:"));
        form.add(txtObservacion);

        int r = JOptionPane.showConfirmDialog(this, form, "Ingreso de stock",
                JOptionPane.OK_CANCEL_OPTION, JOptionPane.PLAIN_MESSAGE);
        if (r != JOptionPane.OK_OPTION) {
            return;
        }

        BigDecimal cantidad = Formato.aDecimal(txtCantidad.getText());
        if (cantidad == null) {
            JOptionPane.showMessageDialog(this, "Ingresa una cantidad válida.",
                    "Dato inválido", JOptionPane.WARNING_MESSAGE);
            return;
        }
        try {
            ProductoDAO.registrarIngreso(p.id(), cantidad, txtObservacion.getText());
            buscar();
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private void avisoSeleccion() {
        JOptionPane.showMessageDialog(this, "Selecciona un producto de la lista.",
                "Sin selección", JOptionPane.INFORMATION_MESSAGE);
    }

    private void mostrarError(SQLException ex) {
        JOptionPane.showMessageDialog(this, Errores.mensaje(ex), "Error", JOptionPane.ERROR_MESSAGE);
    }

    // ------------------------------------------------------------------
    // Modelo de tabla
    // ------------------------------------------------------------------

    @SuppressWarnings("serial")
    private static class ProductoTableModel extends AbstractTableModel {

        private static final String[] COLUMNAS = {
            "Código", "Nombre", "Categoría", "Venta", "Precio (S/)", "Stock", "Stock mín.", "Estado"
        };
        private List<Producto> datos = new ArrayList<>();

        void setDatos(List<Producto> nuevos) {
            datos = nuevos;
            fireTableDataChanged();
        }

        Producto get(int fila) {
            return datos.get(fila);
        }

        long contarBajoStock() {
            return datos.stream().filter(p -> p.activo() && p.bajoStock()).count();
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
            Producto p = datos.get(fila);
            return switch (col) {
                case 0 -> p.codigo();
                case 1 -> p.nombre();
                case 2 -> p.categoria();
                case 3 -> p.porPeso() ? "Por peso (kg)" : "Por unidad";
                case 4 -> Formato.dinero(p.precio());
                case 5 -> Formato.cantidad(p.stockActual());
                case 6 -> Formato.cantidad(p.stockMinimo());
                default -> p.activo() ? "Activo" : "Inactivo";
            };
        }
    }

    /** Rojo = stock bajo, gris = producto inactivo. Numeros alineados a la derecha. */
    @SuppressWarnings("serial")
    private class FilaRenderer extends DefaultTableCellRenderer {
        @Override
        public Component getTableCellRendererComponent(JTable t, Object valor, boolean seleccionada,
                boolean foco, int fila, int col) {
            Component c = super.getTableCellRendererComponent(t, valor, seleccionada, foco, fila, col);
            setHorizontalAlignment(col >= 4 && col <= 6 ? SwingConstants.RIGHT : SwingConstants.LEFT);
            if (!seleccionada) {
                Producto p = modelo.get(fila);
                if (!p.activo()) {
                    c.setForeground(Color.GRAY);
                } else if (p.bajoStock()) {
                    c.setForeground(new Color(0xC62828));
                } else {
                    c.setForeground(t.getForeground());
                }
            }
            return c;
        }
    }
}
