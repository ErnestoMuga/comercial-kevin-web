package kevin.vista;

import java.awt.BorderLayout;
import java.awt.FlowLayout;
import java.awt.GridBagConstraints;
import java.awt.GridBagLayout;
import java.awt.Insets;
import java.awt.Window;
import java.math.BigDecimal;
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

import kevin.dao.CategoriaDAO;
import kevin.dao.ProductoDAO;
import kevin.modelo.Categoria;
import kevin.modelo.Producto;
import kevin.util.Errores;
import kevin.util.Formato;

/** Formulario para crear (original = null) o editar un producto. */
@SuppressWarnings("serial")
public class ProductoDialog extends JDialog {

    private static final String[] UNIDADES = {"UND", "KG"};

    private final Producto original;
    private boolean guardado = false;

    private final JTextField txtCodigo = new JTextField(22);
    private final JTextField txtNombre = new JTextField(22);
    private final JComboBox<Categoria> cboCategoria = new JComboBox<>();
    private final JComboBox<String> cboUnidad =
            new JComboBox<>(new String[] {"Por unidad (UND)", "Por peso (KG)"});
    private final JTextField txtPrecio = new JTextField(22);
    private final JTextField txtStockMinimo = new JTextField(22);

    public ProductoDialog(Window propietario, Producto original) {
        super(propietario, original == null ? "Nuevo producto" : "Editar producto",
                ModalityType.APPLICATION_MODAL);
        this.original = original;

        cargarCategorias();
        construirFormulario();
        if (original != null) {
            cargarDatos();
        }
        pack();
        setResizable(false);
        setLocationRelativeTo(propietario);
    }

    /** true si el producto se guardo correctamente. */
    public boolean guardado() {
        return guardado;
    }

    private void cargarCategorias() {
        try {
            for (Categoria c : CategoriaDAO.listar(null, true)) {
                cboCategoria.addItem(c);
            }
        } catch (SQLException ex) {
            JOptionPane.showMessageDialog(this, Errores.mensaje(ex), "Error", JOptionPane.ERROR_MESSAGE);
        }
    }

    private void construirFormulario() {
        JPanel form = new JPanel(new GridBagLayout());
        form.setBorder(BorderFactory.createEmptyBorder(16, 20, 8, 20));

        fila(form, 0, "Código:", txtCodigo);
        fila(form, 1, "Nombre:", txtNombre);
        fila(form, 2, "Categoría:", cboCategoria);
        fila(form, 3, "Tipo de venta:", cboUnidad);
        fila(form, 4, "Precio de venta (S/):", txtPrecio);
        fila(form, 5, "Stock mínimo:", txtStockMinimo);

        if (original != null) {
            GridBagConstraints g = new GridBagConstraints();
            g.gridx = 0; g.gridy = 6; g.gridwidth = 2;
            g.insets = new Insets(8, 6, 0, 6);
            form.add(new JLabel("El código y el tipo de venta no se pueden cambiar."), g);
        } else {
            GridBagConstraints g = new GridBagConstraints();
            g.gridx = 0; g.gridy = 6; g.gridwidth = 2;
            g.insets = new Insets(8, 6, 0, 6);
            form.add(new JLabel("El stock inicial es 0: se carga con \"Ingreso de stock\"."), g);
        }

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

    private void cargarDatos() {
        txtCodigo.setText(original.codigo());
        txtCodigo.setEnabled(false);
        txtNombre.setText(original.nombre());
        for (int i = 0; i < cboCategoria.getItemCount(); i++) {
            if (cboCategoria.getItemAt(i).id() == original.idCategoria()) {
                cboCategoria.setSelectedIndex(i);
                break;
            }
        }
        cboUnidad.setSelectedIndex(original.porPeso() ? 1 : 0);
        cboUnidad.setEnabled(false);
        txtPrecio.setText(Formato.dinero(original.precio()));
        txtStockMinimo.setText(Formato.cantidad(original.stockMinimo()));
    }

    private void guardar() {
        String codigo = txtCodigo.getText().trim();
        String nombre = txtNombre.getText().trim();
        Categoria categoria = (Categoria) cboCategoria.getSelectedItem();
        BigDecimal precio = Formato.aDecimal(txtPrecio.getText());
        BigDecimal stockMinimo = Formato.aDecimal(txtStockMinimo.getText());

        if (original == null && codigo.isEmpty()) {
            aviso("Ingresa el código del producto.", txtCodigo);
            return;
        }
        if (nombre.isEmpty()) {
            aviso("Ingresa el nombre del producto.", txtNombre);
            return;
        }
        if (categoria == null) {
            aviso("Selecciona una categoría.", cboCategoria);
            return;
        }
        if (precio == null) {
            aviso("Ingresa un precio válido (ejemplo: 4.50).", txtPrecio);
            return;
        }
        if (stockMinimo == null) {
            aviso("Ingresa un stock mínimo válido (puede ser 0).", txtStockMinimo);
            return;
        }

        try {
            if (original == null) {
                ProductoDAO.insertar(codigo, nombre, categoria.id(),
                        UNIDADES[cboUnidad.getSelectedIndex()], precio, stockMinimo);
            } else {
                ProductoDAO.actualizar(original.id(), nombre, categoria.id(), precio, stockMinimo);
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
