package kevin.vista;

import java.awt.BorderLayout;
import java.awt.FlowLayout;

import javax.swing.BorderFactory;
import javax.swing.JButton;
import javax.swing.JFrame;
import javax.swing.JLabel;
import javax.swing.JPanel;
import javax.swing.JTabbedPane;

import kevin.util.Sesion;

@SuppressWarnings("serial")
public class PrincipalFrame extends JFrame {

    public PrincipalFrame() {
        super("Comercial Kevin - Sistema de ventas");
        setDefaultCloseOperation(EXIT_ON_CLOSE);
        setSize(1200, 720);
        setLocationRelativeTo(null);

        JPanel cabecera = new JPanel(new BorderLayout());
        cabecera.setBorder(BorderFactory.createEmptyBorder(8, 14, 8, 14));
        JLabel lblUsuario = new JLabel("Usuario: " + Sesion.actual().nombre()
                + "  (" + Sesion.actual().rol() + ")");
        JButton btnClave = new JButton("Mi contraseña");
        btnClave.addActionListener(e -> CambiarClaveDialog.mostrar(this));
        JButton btnSalir = new JButton("Cerrar sesión");
        btnSalir.addActionListener(e -> cerrarSesion());
        JPanel botones = new JPanel(new FlowLayout(FlowLayout.RIGHT, 8, 0));
        botones.add(btnClave);
        botones.add(btnSalir);
        cabecera.add(lblUsuario, BorderLayout.WEST);
        cabecera.add(botones, BorderLayout.EAST);

        VentasPanel ventas = new VentasPanel();
        ProductosPanel productos = new ProductosPanel();

        JTabbedPane pestanas = new JTabbedPane();
        pestanas.addTab("Nueva venta", new VentaPanel());
        pestanas.addTab("Ventas", ventas);
        pestanas.addTab("Productos", productos);
        pestanas.addTab("Clientes", new ClientesPanel());
        // Categorias y empleados los administra solo el ADMIN
        if (Sesion.esAdmin()) {
            pestanas.addTab("Categorías", new CategoriasPanel());
            pestanas.addTab("Empleados", new EmpleadosPanel());
        }

        // Al entrar a estas pestanas se vuelve a consultar (el stock y las ventas cambian)
        pestanas.addChangeListener(e -> {
            if (pestanas.getSelectedComponent() == productos) {
                productos.recargar();
            } else if (pestanas.getSelectedComponent() == ventas) {
                ventas.recargar();
            }
        });

        add(cabecera, BorderLayout.NORTH);
        add(pestanas, BorderLayout.CENTER);
    }

    private void cerrarSesion() {
        Sesion.cerrar();
        dispose();
        new LoginFrame().setVisible(true);
    }
}
