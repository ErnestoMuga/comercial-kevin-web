package kevin.vista;

import java.awt.BorderLayout;
import java.awt.Color;
import java.awt.Component;
import java.awt.FlowLayout;
import java.awt.event.MouseAdapter;
import java.awt.event.MouseEvent;
import java.math.BigDecimal;
import java.sql.SQLException;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.List;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JComboBox;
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

import kevin.dao.VentaDAO;
import kevin.modelo.VentaResumen;
import kevin.util.Errores;
import kevin.util.Formato;
import kevin.util.Sesion;

/** Historial de ventas: consulta por fechas, ver comprobante y anular (solo ADMIN). */
@SuppressWarnings("serial")
public class VentasPanel extends JPanel {

    private final JTextField txtDesde = new JTextField(Formato.FECHA.format(LocalDate.now()), 9);
    private final JTextField txtHasta = new JTextField(Formato.FECHA.format(LocalDate.now()), 9);
    private final JComboBox<String> cboEstado = new JComboBox<>(new String[] {"Todas", "Emitidas", "Anuladas"});
    private final JButton btnBuscar = new JButton("Buscar");

    private final VentaTableModel modelo = new VentaTableModel();
    private final JTable tabla = new JTable(modelo);

    private final JButton btnVer = new JButton("Ver comprobante");
    private final JButton btnAnular = new JButton("Anular venta");
    private final JLabel lblResumen = new JLabel(" ", SwingConstants.RIGHT);

    public VentasPanel() {
        setLayout(new BorderLayout(8, 8));
        setBorder(BorderFactory.createEmptyBorder(12, 12, 12, 12));

        JPanel filtros = new JPanel(new FlowLayout(FlowLayout.LEFT, 8, 0));
        filtros.add(new JLabel("Desde (dd/mm/aaaa):"));
        filtros.add(txtDesde);
        filtros.add(new JLabel("Hasta:"));
        filtros.add(txtHasta);
        filtros.add(new JLabel("Estado:"));
        filtros.add(cboEstado);
        filtros.add(btnBuscar);
        add(filtros, BorderLayout.NORTH);

        tabla.setRowHeight(26);
        tabla.setSelectionMode(ListSelectionModel.SINGLE_SELECTION);
        tabla.getTableHeader().setReorderingAllowed(false);
        tabla.setDefaultRenderer(Object.class, new FilaRenderer());
        int[] anchos = {70, 130, 120, 240, 160, 90, 100, 80};
        for (int i = 0; i < anchos.length; i++) {
            tabla.getColumnModel().getColumn(i).setPreferredWidth(anchos[i]);
        }
        add(new JScrollPane(tabla), BorderLayout.CENTER);

        JPanel acciones = new JPanel(new FlowLayout(FlowLayout.LEFT, 8, 0));
        acciones.add(btnVer);
        if (Sesion.esAdmin()) {
            acciones.add(btnAnular);
        }
        JPanel sur = new JPanel(new BorderLayout());
        sur.add(acciones, BorderLayout.WEST);
        sur.add(lblResumen, BorderLayout.EAST);
        add(sur, BorderLayout.SOUTH);

        btnBuscar.addActionListener(e -> buscar());
        txtDesde.addActionListener(e -> buscar());
        txtHasta.addActionListener(e -> buscar());
        cboEstado.addActionListener(e -> buscar());
        btnVer.addActionListener(e -> ver());
        btnAnular.addActionListener(e -> anular());
        tabla.getSelectionModel().addListSelectionListener(e -> actualizarBotones());
        tabla.addMouseListener(new MouseAdapter() {
            @Override
            public void mouseClicked(MouseEvent e) {
                if (e.getClickCount() == 2) {
                    ver();
                }
            }
        });

        buscar();
    }

    /** Vuelve a consultar (se usa al entrar a la pestana). */
    public void recargar() {
        buscar();
    }

    private void buscar() {
        LocalDate desde;
        LocalDate hasta;
        try {
            desde = LocalDate.parse(txtDesde.getText().trim(), Formato.FECHA);
            hasta = LocalDate.parse(txtHasta.getText().trim(), Formato.FECHA);
        } catch (DateTimeParseException ex) {
            JOptionPane.showMessageDialog(this, "Escribe las fechas con el formato dd/mm/aaaa (ejemplo: 19/10/2026).",
                    "Fecha inválida", JOptionPane.WARNING_MESSAGE);
            return;
        }
        if (hasta.isBefore(desde)) {
            JOptionPane.showMessageDialog(this, "La fecha \"Hasta\" no puede ser anterior a \"Desde\".",
                    "Fechas inválidas", JOptionPane.WARNING_MESSAGE);
            return;
        }

        String estado = switch (cboEstado.getSelectedIndex()) {
            case 1 -> "EMITIDA";
            case 2 -> "ANULADA";
            default -> null;
        };

        try {
            modelo.setDatos(VentaDAO.listar(desde, hasta, estado));
            BigDecimal vendido = BigDecimal.ZERO;
            int emitidas = 0;
            for (VentaResumen v : modelo.datos()) {
                if (!v.anulada()) {
                    vendido = vendido.add(v.total());
                    emitidas++;
                }
            }
            lblResumen.setText(emitidas + " venta(s) emitida(s)  |  Total vendido: S/ " + Formato.dinero(vendido));
            actualizarBotones();
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private VentaResumen seleccionada() {
        int fila = tabla.getSelectedRow();
        return fila < 0 ? null : modelo.get(fila);
    }

    private void actualizarBotones() {
        VentaResumen v = seleccionada();
        btnVer.setEnabled(v != null);
        btnAnular.setEnabled(v != null && !v.anulada());
    }

    private void ver() {
        VentaResumen v = seleccionada();
        if (v != null) {
            ComprobanteDialog.abrir(this, v.id());
        }
    }

    private void anular() {
        VentaResumen v = seleccionada();
        if (v == null) {
            return;
        }
        Object motivo = JOptionPane.showInputDialog(this,
                "Anular la venta " + v.comprobante() + " por S/ " + Formato.dinero(v.total())
                        + ".\nEl stock de los productos será devuelto.\n\nMotivo de la anulación:",
                "Anular venta", JOptionPane.WARNING_MESSAGE, null, null, "");
        if (motivo == null) {
            return;
        }
        try {
            VentaDAO.anular(v.id(), motivo.toString());
            buscar();
            JOptionPane.showMessageDialog(this, "Venta anulada. El stock fue restituido.",
                    "Venta anulada", JOptionPane.INFORMATION_MESSAGE);
        } catch (SQLException ex) {
            mostrarError(ex);
        }
    }

    private void mostrarError(SQLException ex) {
        JOptionPane.showMessageDialog(this, Errores.mensaje(ex), "Error", JOptionPane.ERROR_MESSAGE);
    }

    @SuppressWarnings("serial")
    private static class VentaTableModel extends AbstractTableModel {

        private static final String[] COLUMNAS = {
            "N.° venta", "Fecha", "Comprobante", "Cliente", "Vendedor", "Total (S/)", "Pago", "Estado"
        };
        private List<VentaResumen> datos = new ArrayList<>();

        void setDatos(List<VentaResumen> nuevos) {
            datos = nuevos;
            fireTableDataChanged();
        }

        List<VentaResumen> datos() {
            return datos;
        }

        VentaResumen get(int fila) {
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
            VentaResumen v = datos.get(fila);
            return switch (col) {
                case 0 -> String.valueOf(v.id());
                case 1 -> Formato.fechaHora(v.fecha());
                case 2 -> ("BOLETA".equals(v.tipoComprobante()) ? "Boleta " : "Factura ") + v.comprobante();
                case 3 -> v.cliente();
                case 4 -> v.vendedor();
                case 5 -> Formato.dinero(v.total());
                case 6 -> Formato.medioPago(v.medioPago());
                default -> v.anulada() ? "Anulada" : "Emitida";
            };
        }
    }

    @SuppressWarnings("serial")
    private class FilaRenderer extends DefaultTableCellRenderer {
        @Override
        public Component getTableCellRendererComponent(JTable t, Object valor, boolean seleccionada,
                boolean foco, int fila, int col) {
            Component c = super.getTableCellRendererComponent(t, valor, seleccionada, foco, fila, col);
            setHorizontalAlignment(col == 5 ? SwingConstants.RIGHT : SwingConstants.LEFT);
            if (!seleccionada) {
                c.setForeground(modelo.get(fila).anulada() ? new Color(0xC62828) : t.getForeground());
            }
            return c;
        }
    }
}
