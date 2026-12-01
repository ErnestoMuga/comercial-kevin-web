package kevin.vista;

import java.awt.BorderLayout;
import java.awt.Color;
import java.awt.FlowLayout;
import java.awt.Font;
import java.awt.GridLayout;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;

import javax.swing.BorderFactory;
import javax.swing.BoxLayout;
import javax.swing.JButton;
import javax.swing.JComboBox;
import javax.swing.JLabel;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.JScrollPane;
import javax.swing.JSplitPane;
import javax.swing.JTable;
import javax.swing.JTextField;
import javax.swing.ListSelectionModel;
import javax.swing.SwingConstants;
import javax.swing.SwingUtilities;
import javax.swing.event.DocumentEvent;
import javax.swing.event.DocumentListener;
import javax.swing.table.AbstractTableModel;
import javax.swing.table.DefaultTableCellRenderer;

import kevin.dao.ClienteDAO;
import kevin.dao.ProductoDAO;
import kevin.dao.VentaDAO;
import kevin.modelo.Cliente;
import kevin.modelo.ItemVenta;
import kevin.modelo.Producto;
import kevin.modelo.ResultadoVenta;
import kevin.util.Errores;
import kevin.util.Formato;

/** Pantalla de venta: cliente, carrito de productos, pago y comprobante. */
@SuppressWarnings("serial")
public class VentaPanel extends JPanel {

    private static final String[] MEDIOS_CODIGO = {"EFECTIVO", "TARJETA", "YAPE_PLIN", "TRANSFERENCIA"};
    private static final String[] MEDIOS_TEXTO = {"Efectivo", "Tarjeta", "Yape / Plin", "Transferencia"};
    private static final BigDecimal IGV_TASA = BigDecimal.valueOf(18);
    private static final BigDecimal IGV_BASE = BigDecimal.valueOf(118);

    // --- Cliente ---
    private final JComboBox<String> cboTipoDoc = new JComboBox<>(new String[] {"DNI", "RUC", "CE"});
    private final JTextField txtDocumento = new JTextField(14);
    private final JButton btnBuscarCliente = new JButton("Buscar cliente");
    private final JLabel lblCliente = new JLabel("Sin cliente seleccionado");
    private Cliente cliente;

    // --- Productos ---
    private final JTextField txtProducto = new JTextField(18);
    private final JButton btnBuscarProducto = new JButton("Buscar");
    private final ResultadoTableModel resultados = new ResultadoTableModel();
    private final JTable tablaResultados = new JTable(resultados);
    private final JTextField txtCantidad = new JTextField("1", 6);
    private final JButton btnAgregar = new JButton("Agregar al carrito");

    // --- Carrito ---
    private final CarritoTableModel carrito = new CarritoTableModel();
    private final JTable tablaCarrito = new JTable(carrito);
    private final JButton btnQuitar = new JButton("Quitar");
    private final JButton btnVaciar = new JButton("Vaciar");
    private final JLabel lblSubtotal = new JLabel("0.00", SwingConstants.RIGHT);
    private final JLabel lblIgv = new JLabel("0.00", SwingConstants.RIGHT);
    private final JLabel lblTotal = new JLabel("0.00", SwingConstants.RIGHT);

    // --- Pago ---
    private final JComboBox<String> cboComprobante = new JComboBox<>(new String[] {"Boleta", "Factura"});
    private final JComboBox<String> cboMedio = new JComboBox<>(MEDIOS_TEXTO);
    private final JTextField txtMonto = new JTextField(10);
    private final JLabel lblVuelto = new JLabel("0.00", SwingConstants.RIGHT);
    private final JButton btnCobrar = new JButton("COBRAR Y EMITIR COMPROBANTE");

    public VentaPanel() {
        setLayout(new BorderLayout(8, 8));
        setBorder(BorderFactory.createEmptyBorder(12, 12, 12, 12));

        add(construirCliente(), BorderLayout.NORTH);

        JSplitPane division = new JSplitPane(JSplitPane.HORIZONTAL_SPLIT,
                construirProductos(), construirCarrito());
        division.setResizeWeight(0.48);
        division.setBorder(null);
        add(division, BorderLayout.CENTER);

        conectarEventos();
        actualizarTotales();
        buscarProductos();
    }

    // ------------------------------------------------------------------
    // Construccion de la pantalla
    // ------------------------------------------------------------------

    private JPanel construirCliente() {
        JPanel panel = new JPanel(new FlowLayout(FlowLayout.LEFT, 8, 4));
        panel.setBorder(BorderFactory.createTitledBorder("1. Cliente"));
        panel.add(new JLabel("Documento:"));
        panel.add(cboTipoDoc);
        panel.add(txtDocumento);
        panel.add(btnBuscarCliente);
        lblCliente.setFont(lblCliente.getFont().deriveFont(Font.BOLD));
        panel.add(lblCliente);
        return panel;
    }

    private JPanel construirProductos() {
        JPanel panel = new JPanel(new BorderLayout(6, 6));
        panel.setBorder(BorderFactory.createTitledBorder("2. Productos"));

        JPanel busqueda = new JPanel(new FlowLayout(FlowLayout.LEFT, 6, 2));
        busqueda.add(new JLabel("Código o nombre:"));
        busqueda.add(txtProducto);
        busqueda.add(btnBuscarProducto);
        panel.add(busqueda, BorderLayout.NORTH);

        tablaResultados.setRowHeight(24);
        tablaResultados.setSelectionMode(ListSelectionModel.SINGLE_SELECTION);
        tablaResultados.getTableHeader().setReorderingAllowed(false);
        tablaResultados.setDefaultRenderer(Object.class, new DefaultTableCellRenderer() {
            @Override
            public java.awt.Component getTableCellRendererComponent(JTable t, Object v, boolean sel,
                    boolean foco, int fila, int col) {
                java.awt.Component c = super.getTableCellRendererComponent(t, v, sel, foco, fila, col);
                setHorizontalAlignment(col == 2 || col == 3 ? SwingConstants.RIGHT : SwingConstants.LEFT);
                if (!sel) {
                    Producto p = resultados.get(fila);
                    c.setForeground(p.stockActual().signum() <= 0 ? Color.GRAY : t.getForeground());
                }
                return c;
            }
        });
        int[] anchos = {70, 200, 70, 70, 90};
        for (int i = 0; i < anchos.length; i++) {
            tablaResultados.getColumnModel().getColumn(i).setPreferredWidth(anchos[i]);
        }
        panel.add(new JScrollPane(tablaResultados), BorderLayout.CENTER);

        JPanel agregar = new JPanel(new FlowLayout(FlowLayout.LEFT, 6, 2));
        agregar.add(new JLabel("Cantidad:"));
        agregar.add(txtCantidad);
        agregar.add(btnAgregar);
        panel.add(agregar, BorderLayout.SOUTH);
        return panel;
    }

    private JPanel construirCarrito() {
        JPanel panel = new JPanel(new BorderLayout(6, 6));
        panel.setBorder(BorderFactory.createTitledBorder("3. Carrito y cobro"));

        tablaCarrito.setRowHeight(24);
        tablaCarrito.setSelectionMode(ListSelectionModel.SINGLE_SELECTION);
        tablaCarrito.getTableHeader().setReorderingAllowed(false);
        DefaultTableCellRenderer derecha = new DefaultTableCellRenderer();
        derecha.setHorizontalAlignment(SwingConstants.RIGHT);
        for (int col = 1; col <= 3; col++) {
            tablaCarrito.getColumnModel().getColumn(col).setCellRenderer(derecha);
        }
        int[] anchos = {220, 70, 80, 90};
        for (int i = 0; i < anchos.length; i++) {
            tablaCarrito.getColumnModel().getColumn(i).setPreferredWidth(anchos[i]);
        }
        panel.add(new JScrollPane(tablaCarrito), BorderLayout.CENTER);

        JPanel sur = new JPanel();
        sur.setLayout(new BoxLayout(sur, BoxLayout.Y_AXIS));

        JPanel botonesCarrito = new JPanel(new FlowLayout(FlowLayout.LEFT, 6, 2));
        botonesCarrito.add(btnQuitar);
        botonesCarrito.add(btnVaciar);
        sur.add(botonesCarrito);

        JPanel totales = new JPanel(new GridLayout(3, 2, 6, 2));
        totales.add(new JLabel("Subtotal (base imponible):"));
        totales.add(lblSubtotal);
        totales.add(new JLabel("IGV (18%, incluido en los precios):"));
        totales.add(lblIgv);
        JLabel etiquetaTotal = new JLabel("TOTAL S/");
        etiquetaTotal.setFont(etiquetaTotal.getFont().deriveFont(Font.BOLD, 18f));
        lblTotal.setFont(lblTotal.getFont().deriveFont(Font.BOLD, 18f));
        totales.add(etiquetaTotal);
        totales.add(lblTotal);
        totales.setBorder(BorderFactory.createEmptyBorder(6, 6, 6, 6));
        sur.add(totales);

        JPanel pago = new JPanel(new GridLayout(4, 2, 6, 4));
        pago.setBorder(BorderFactory.createEmptyBorder(0, 6, 6, 6));
        pago.add(new JLabel("Comprobante:"));
        pago.add(cboComprobante);
        pago.add(new JLabel("Medio de pago:"));
        pago.add(cboMedio);
        pago.add(new JLabel("Monto recibido (efectivo):"));
        pago.add(txtMonto);
        pago.add(new JLabel("Vuelto:"));
        pago.add(lblVuelto);
        sur.add(pago);

        btnCobrar.setFont(btnCobrar.getFont().deriveFont(Font.BOLD, 14f));
        JPanel cobrar = new JPanel(new BorderLayout());
        cobrar.setBorder(BorderFactory.createEmptyBorder(4, 6, 6, 6));
        cobrar.add(btnCobrar, BorderLayout.CENTER);
        sur.add(cobrar);

        panel.add(sur, BorderLayout.SOUTH);
        return panel;
    }

    private void conectarEventos() {
        btnBuscarCliente.addActionListener(e -> buscarCliente());
        txtDocumento.addActionListener(e -> buscarCliente());

        btnBuscarProducto.addActionListener(e -> buscarProductos());
        txtProducto.addActionListener(e -> buscarProductos());
        btnAgregar.addActionListener(e -> agregar());
        txtCantidad.addActionListener(e -> agregar());
        tablaResultados.addMouseListener(new java.awt.event.MouseAdapter() {
            @Override
            public void mouseClicked(java.awt.event.MouseEvent e) {
                if (e.getClickCount() == 2) {
                    agregar();
                }
            }
        });

        btnQuitar.addActionListener(e -> quitar());
        btnVaciar.addActionListener(e -> {
            carrito.vaciar();
            actualizarTotales();
        });

        cboMedio.addActionListener(e -> actualizarPago());
        txtMonto.getDocument().addDocumentListener(new DocumentListener() {
            @Override
            public void insertUpdate(DocumentEvent e) {
                actualizarPago();
            }

            @Override
            public void removeUpdate(DocumentEvent e) {
                actualizarPago();
            }

            @Override
            public void changedUpdate(DocumentEvent e) {
                actualizarPago();
            }
        });
        btnCobrar.addActionListener(e -> cobrar());
    }

    // ------------------------------------------------------------------
    // Cliente
    // ------------------------------------------------------------------

    private void buscarCliente() {
        String tipo = (String) cboTipoDoc.getSelectedItem();
        String numero = txtDocumento.getText().trim();
        if (numero.isEmpty()) {
            aviso("Ingresa el número de documento del cliente.");
            return;
        }
        try {
            Optional<Cliente> encontrado = ClienteDAO.porDocumento(tipo, numero);
            if (encontrado.isEmpty()) {
                int r = JOptionPane.showConfirmDialog(this,
                        "No existe un cliente con " + tipo + " " + numero + ".\n¿Deseas registrarlo ahora?",
                        "Cliente no encontrado", JOptionPane.YES_NO_OPTION);
                if (r == JOptionPane.YES_OPTION) {
                    registrarCliente(tipo, numero);
                }
                return;
            }
            if (!encontrado.get().activo()) {
                JOptionPane.showMessageDialog(this, "El cliente está inactivo. Consulta con el administrador.",
                        "Cliente inactivo", JOptionPane.WARNING_MESSAGE);
                return;
            }
            seleccionarCliente(encontrado.get());
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private void registrarCliente(String tipo, String numero) {
        ClienteDialog dialogo = new ClienteDialog(SwingUtilities.getWindowAncestor(this), null);
        dialogo.precargar(tipo, numero);
        dialogo.setVisible(true);
        if (dialogo.guardado()) {
            buscarCliente();
        }
    }

    private void seleccionarCliente(Cliente c) {
        cliente = c;
        lblCliente.setText(c.nombre() + "  (" + c.tipoDocumento() + " " + c.numeroDocumento() + ")");
        // Sugerencia: factura para RUC, boleta para el resto
        cboComprobante.setSelectedIndex("RUC".equals(c.tipoDocumento()) ? 1 : 0);
        txtProducto.requestFocus();
    }

    // ------------------------------------------------------------------
    // Productos y carrito
    // ------------------------------------------------------------------

    private void buscarProductos() {
        try {
            List<Producto> lista = ProductoDAO.listar(txtProducto.getText().trim(), null, true);
            resultados.setDatos(lista);
            if (lista.size() == 1) {
                tablaResultados.setRowSelectionInterval(0, 0);
                txtCantidad.requestFocus();
                txtCantidad.selectAll();
            }
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private void agregar() {
        int fila = tablaResultados.getSelectedRow();
        if (fila < 0) {
            aviso("Selecciona un producto de la lista.");
            return;
        }
        Producto p = resultados.get(fila);

        BigDecimal cantidad = Formato.aDecimal(txtCantidad.getText());
        if (cantidad == null || cantidad.signum() <= 0) {
            aviso("Ingresa una cantidad válida mayor a 0.");
            return;
        }
        if (!p.porPeso() && cantidad.stripTrailingZeros().scale() > 0) {
            aviso("\"" + p.nombre() + "\" se vende por unidad: ingresa una cantidad entera.");
            return;
        }
        cantidad = cantidad.setScale(3, RoundingMode.HALF_UP);
        if (cantidad.signum() <= 0) {
            aviso("La cantidad es demasiado pequeña.");
            return;
        }

        BigDecimal enCarrito = carrito.cantidadDe(p.id());
        if (enCarrito.add(cantidad).compareTo(p.stockActual()) > 0) {
            aviso("Stock insuficiente de \"" + p.nombre() + "\".\nDisponible: " + Formato.cantidad(p.stockActual())
                    + (enCarrito.signum() > 0 ? "  (ya tienes " + Formato.cantidad(enCarrito) + " en el carrito)" : ""));
            return;
        }

        carrito.agregar(p, cantidad);
        actualizarTotales();
        txtCantidad.setText("1");
        txtProducto.requestFocus();
        txtProducto.selectAll();
    }

    private void quitar() {
        int fila = tablaCarrito.getSelectedRow();
        if (fila < 0) {
            aviso("Selecciona una línea del carrito.");
            return;
        }
        carrito.quitar(fila);
        actualizarTotales();
    }

    // ------------------------------------------------------------------
    // Totales y pago (solo informativo: Oracle recalcula todo al cobrar)
    // ------------------------------------------------------------------

    private BigDecimal total() {
        return carrito.total();
    }

    private BigDecimal igv(BigDecimal total) {
        return total.multiply(IGV_TASA).divide(IGV_BASE, 2, RoundingMode.HALF_UP);
    }

    private void actualizarTotales() {
        BigDecimal total = total();
        BigDecimal igv = igv(total);
        lblTotal.setText(Formato.dinero(total));
        lblIgv.setText(Formato.dinero(igv));
        lblSubtotal.setText(Formato.dinero(total.subtract(igv)));
        actualizarPago();
    }

    private boolean esEfectivo() {
        return "EFECTIVO".equals(MEDIOS_CODIGO[cboMedio.getSelectedIndex()]);
    }

    private void actualizarPago() {
        boolean efectivo = esEfectivo();
        txtMonto.setEnabled(efectivo);
        if (!efectivo) {
            lblVuelto.setText("0.00");
            return;
        }
        BigDecimal monto = Formato.aDecimal(txtMonto.getText());
        BigDecimal total = total();
        if (monto == null || monto.compareTo(total) < 0) {
            lblVuelto.setText("0.00");
        } else {
            lblVuelto.setText(Formato.dinero(monto.subtract(total)));
        }
    }

    // ------------------------------------------------------------------
    // Cobro
    // ------------------------------------------------------------------

    private void cobrar() {
        if (cliente == null) {
            aviso("Primero identifica al cliente (documento y botón \"Buscar cliente\").");
            txtDocumento.requestFocus();
            return;
        }
        if (carrito.getRowCount() == 0) {
            aviso("El carrito está vacío.");
            return;
        }

        boolean factura = cboComprobante.getSelectedIndex() == 1;
        if (factura && !"RUC".equals(cliente.tipoDocumento())) {
            aviso("La factura solo se emite a clientes con RUC.\nElige boleta o busca un cliente con RUC.");
            return;
        }

        BigDecimal total = total();
        String medio = MEDIOS_CODIGO[cboMedio.getSelectedIndex()];
        BigDecimal monto = null;
        if (esEfectivo()) {
            monto = Formato.aDecimal(txtMonto.getText());
            if (monto == null || monto.compareTo(total) < 0) {
                aviso("Ingresa el monto recibido en efectivo (debe ser igual o mayor al total: S/ "
                        + Formato.dinero(total) + ").");
                txtMonto.requestFocus();
                return;
            }
        }

        int r = JOptionPane.showConfirmDialog(this,
                "Cliente: " + cliente.nombre() + "\nTotal a cobrar: S/ " + Formato.dinero(total)
                        + "\nMedio de pago: " + MEDIOS_TEXTO[cboMedio.getSelectedIndex()]
                        + "\n\n¿Confirmar la venta?",
                "Confirmar venta", JOptionPane.YES_NO_OPTION);
        if (r != JOptionPane.YES_OPTION) {
            return;
        }

        try {
            ResultadoVenta resultado = VentaDAO.registrar(cliente.id(), factura ? "FACTURA" : "BOLETA",
                    medio, monto, carrito.items());
            nuevaVenta();
            ComprobanteDialog.abrir(this, resultado.idVenta());
            buscarProductos(); // refresca el stock mostrado
        } catch (SQLException ex) {
            mostrarError(ex);
            buscarProductos(); // por si el stock cambio mientras se armaba la venta
        }
    }

    /** Deja la pantalla lista para la siguiente venta. */
    private void nuevaVenta() {
        carrito.vaciar();
        cliente = null;
        lblCliente.setText("Sin cliente seleccionado");
        txtDocumento.setText("");
        txtMonto.setText("");
        txtCantidad.setText("1");
        cboComprobante.setSelectedIndex(0);
        actualizarTotales();
        txtDocumento.requestFocus();
    }

    private void aviso(String mensaje) {
        JOptionPane.showMessageDialog(this, mensaje, "Atención", JOptionPane.WARNING_MESSAGE);
    }

    private void mostrarError(SQLException ex) {
        JOptionPane.showMessageDialog(this, Errores.mensaje(ex), "No se pudo completar", JOptionPane.ERROR_MESSAGE);
    }

    // ------------------------------------------------------------------
    // Modelos de tabla
    // ------------------------------------------------------------------

    @SuppressWarnings("serial")
    private static class ResultadoTableModel extends AbstractTableModel {

        private static final String[] COLUMNAS = {"Código", "Producto", "Precio (S/)", "Stock", "Venta"};
        private List<Producto> datos = new ArrayList<>();

        void setDatos(List<Producto> nuevos) {
            datos = nuevos;
            fireTableDataChanged();
        }

        Producto get(int fila) {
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
            Producto p = datos.get(fila);
            return switch (col) {
                case 0 -> p.codigo();
                case 1 -> p.nombre();
                case 2 -> Formato.dinero(p.precio());
                case 3 -> Formato.cantidad(p.stockActual());
                default -> p.porPeso() ? "Por kg" : "Por unidad";
            };
        }
    }

    private static class Linea {
        final Producto producto;
        BigDecimal cantidad;

        Linea(Producto producto, BigDecimal cantidad) {
            this.producto = producto;
            this.cantidad = cantidad;
        }

        BigDecimal subtotal() {
            return cantidad.multiply(producto.precio()).setScale(2, RoundingMode.HALF_UP);
        }
    }

    @SuppressWarnings("serial")
    private static class CarritoTableModel extends AbstractTableModel {

        private static final String[] COLUMNAS = {"Producto", "Cant.", "P. unit.", "Subtotal"};
        private final List<Linea> lineas = new ArrayList<>();

        void agregar(Producto p, BigDecimal cantidad) {
            for (Linea l : lineas) {
                if (l.producto.id() == p.id()) {
                    l.cantidad = l.cantidad.add(cantidad);
                    fireTableDataChanged();
                    return;
                }
            }
            lineas.add(new Linea(p, cantidad));
            fireTableDataChanged();
        }

        void quitar(int fila) {
            lineas.remove(fila);
            fireTableDataChanged();
        }

        void vaciar() {
            lineas.clear();
            fireTableDataChanged();
        }

        BigDecimal cantidadDe(long idProducto) {
            return lineas.stream().filter(l -> l.producto.id() == idProducto)
                    .map(l -> l.cantidad).findFirst().orElse(BigDecimal.ZERO);
        }

        BigDecimal total() {
            return lineas.stream().map(Linea::subtotal).reduce(BigDecimal.ZERO, BigDecimal::add);
        }

        List<ItemVenta> items() {
            List<ItemVenta> items = new ArrayList<>();
            for (Linea l : lineas) {
                items.add(new ItemVenta(l.producto.id(), l.cantidad));
            }
            return items;
        }

        @Override
        public int getRowCount() {
            return lineas.size();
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
            Linea l = lineas.get(fila);
            return switch (col) {
                case 0 -> l.producto.nombre();
                case 1 -> Formato.cantidad(l.cantidad);
                case 2 -> Formato.dinero(l.producto.precio());
                default -> Formato.dinero(l.subtotal());
            };
        }
    }
}
