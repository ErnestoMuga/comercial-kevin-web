package kevin.web;

import java.util.TimeZone;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

@SpringBootApplication
public class ComercialKevinWebApplication {

    public static void main(String[] args) {
        // El negocio trabaja en hora de Lima, sin importar donde este el servidor (nube = UTC)
        TimeZone.setDefault(TimeZone.getTimeZone("America/Lima"));
        // Evita el error ORA-01882 (region de zona horaria) con algunos servidores
        System.setProperty("oracle.jdbc.timezoneAsRegion", "false");
        // Los reportes PDF usan clases graficas de Java: el servidor no tiene pantalla
        System.setProperty("java.awt.headless", "true");
        SpringApplication.run(ComercialKevinWebApplication.class, args);
    }
}
