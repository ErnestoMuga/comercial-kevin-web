package kevin.web.seguridad;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.ControllerAdvice;
import org.springframework.web.bind.annotation.ModelAttribute;
import org.springframework.web.bind.annotation.SessionAttribute;

import kevin.web.modelo.CajaAbierta;
import kevin.web.repositorio.CajaRepositorio;

/**
 * Datos disponibles en todas las plantillas:
 * ${usuario} el empleado conectado, ${pv} el punto de venta elegido al entrar y
 * ${cajaPropia} su caja abierta en ese punto (null si esta cerrada) y
 * ${sesionInfo} desde cuando esta conectado (para el reloj del menu de usuario).
 */
@ControllerAdvice
public class AtributosGlobales {

    private final CajaRepositorio cajas;

    public AtributosGlobales(CajaRepositorio cajas) {
        this.cajas = cajas;
    }

    @ModelAttribute("usuario")
    public UsuarioSistema usuario(@AuthenticationPrincipal UsuarioSistema usuario) {
        return usuario;
    }

    @ModelAttribute("pv")
    public PuntoVentaSesion puntoVenta(@SessionAttribute(name = PuntoVentaSesion.ATRIBUTO, required = false) PuntoVentaSesion pv) {
        return pv;
    }

    @ModelAttribute("sesionInfo")
    public SesionInfo sesionInfo(@SessionAttribute(name = SesionInfo.ATRIBUTO, required = false) Long inicio) {
        return inicio == null ? null : SesionInfo.desde(inicio);
    }

    @ModelAttribute("cajaPropia")
    public CajaAbierta cajaPropia(@AuthenticationPrincipal UsuarioSistema usuario,
                                  @SessionAttribute(name = PuntoVentaSesion.ATRIBUTO, required = false) PuntoVentaSesion pv) {
        if (usuario == null || pv == null) {
            return null;
        }
        try {
            return cajas.abiertaDe(usuario.id(), pv.id()).orElse(null);
        } catch (RuntimeException e) {
            return null;   // el menu no debe romper la pagina si la consulta falla
        }
    }
}
