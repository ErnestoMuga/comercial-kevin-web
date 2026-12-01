package kevin;

import javax.swing.SwingUtilities;

import com.formdev.flatlaf.FlatLightLaf;

import kevin.vista.LoginFrame;

public class Main {

    public static void main(String[] args) {
        FlatLightLaf.setup();
        SwingUtilities.invokeLater(() -> new LoginFrame().setVisible(true));
    }
}
