// Comercial Kevin (web) - pequenos comportamientos de la interfaz

// 1) Confirmacion antes de enviar formularios marcados con data-confirmar.
//    Opcionales: data-confirmar-titulo, data-confirmar-boton,
//    data-confirmar-tipo (primary | danger | warning | success)
var ventanaConfirmar = document.getElementById('modalConfirmar');
var formularioPendiente = null;

document.addEventListener('submit', function (evento) {
  var formulario = evento.target;
  var mensaje = formulario.dataset ? formulario.dataset.confirmar : null;
  if (!mensaje) { return; }

  // Si ya fue confirmado, deja que se envie
  if (formulario.dataset.confirmado === 'si') { return; }

  evento.preventDefault();

  // Sin la ventana (o sin Bootstrap) se usa la confirmacion del navegador
  if (!ventanaConfirmar || !window.bootstrap) {
    if (window.confirm(mensaje)) { formulario.dataset.confirmado = 'si'; formulario.submit(); }
    return;
  }

  var tipo = formulario.dataset.confirmarTipo || 'primary';
  var iconos = { primary: 'bi-question-lg', danger: 'bi-exclamation-triangle', warning: 'bi-exclamation-lg', success: 'bi-check-lg' };
  var icono = ventanaConfirmar.querySelector('#confirmarIcono');
  icono.className = 'rounded-circle d-inline-flex align-items-center justify-content-center mb-3 bg-' + tipo + '-subtle text-' + tipo;
  icono.querySelector('i').className = 'bi ' + (iconos[tipo] || iconos.primary);
  ventanaConfirmar.querySelector('#confirmarTitulo').textContent = formulario.dataset.confirmarTitulo || 'Confirmar acción';
  ventanaConfirmar.querySelector('#confirmarMensaje').textContent = mensaje;
  var aceptar = ventanaConfirmar.querySelector('#confirmarAceptar');
  aceptar.textContent = formulario.dataset.confirmarBoton || 'Confirmar';
  aceptar.className = 'btn px-4 btn-' + tipo;

  formularioPendiente = formulario;
  window.bootstrap.Modal.getOrCreateInstance(ventanaConfirmar).show();
});

if (ventanaConfirmar) {
  ventanaConfirmar.querySelector('#confirmarAceptar').addEventListener('click', function () {
    var formulario = formularioPendiente;
    formularioPendiente = null;
    if (!formulario) { return; }
    this.disabled = true;               // evita doble envio
    formulario.dataset.confirmado = 'si';
    formulario.submit();
  });
  ventanaConfirmar.addEventListener('shown.bs.modal', function () {
    ventanaConfirmar.querySelector('#confirmarAceptar').focus();
  });
  ventanaConfirmar.addEventListener('hidden.bs.modal', function () {
    formularioPendiente = null;
    ventanaConfirmar.querySelector('#confirmarAceptar').disabled = false;
  });
}

// 1b) Boton para ocultar o mostrar el menu lateral (se recuerda en el navegador)
var botonMenu = document.getElementById('btnMenu');
if (botonMenu) {
  botonMenu.addEventListener('click', function () {
    var oculto = document.documentElement.classList.toggle('menu-oculto');
    try { localStorage.setItem('kevinMenu', oculto ? 'oculto' : 'visible'); } catch (e) { /* sin almacenamiento */ }
  });
}

// 1c) Reloj del menu de usuario: "tiempo activo" desde el inicio de sesion
//     (el servidor da los segundos ya transcurridos; el navegador solo los va sumando)
var relojes = document.querySelectorAll('.k-reloj');
if (relojes.length) {
  var segundosBase = parseInt(relojes[0].dataset.segundos, 10) || 0;
  var arranque = Date.now();
  var dos = function (n) { return (n < 10 ? '0' : '') + n; };
  var pintarReloj = function () {
    var s = segundosBase + Math.floor((Date.now() - arranque) / 1000);
    var texto = dos(Math.floor(s / 3600)) + ':' + dos(Math.floor((s % 3600) / 60)) + ':' + dos(s % 60);
    relojes.forEach(function (r) { r.textContent = texto; });
  };
  pintarReloj();
  window.setInterval(pintarReloj, 1000);
}

// 2) Ventana de "Ingreso de stock": carga los datos del producto elegido
var ventanaIngreso = document.getElementById('modalIngreso');
if (ventanaIngreso) {
  ventanaIngreso.addEventListener('show.bs.modal', function (evento) {
    var boton = evento.relatedTarget;
    ventanaIngreso.querySelector('input[name="id"]').value = boton.dataset.id;
    ventanaIngreso.querySelector('#ingresoNombre').textContent = boton.dataset.nombre;
    ventanaIngreso.querySelector('#ingresoUnidad').textContent = boton.dataset.unidad;
    ventanaIngreso.querySelector('#ingresoCantidad').value = '';
    ventanaIngreso.querySelector('#ingresoObs').value = '';
  });
  ventanaIngreso.addEventListener('shown.bs.modal', function () {
    ventanaIngreso.querySelector('#ingresoCantidad').focus();
  });
}

// 3) Los mensajes de exito se ocultan solos a los 6 segundos
window.setTimeout(function () {
  document.querySelectorAll('.alert-success.alert-dismissible').forEach(function (alerta) {
    if (window.bootstrap) {
      window.bootstrap.Alert.getOrCreateInstance(alerta).close();
    }
  });
}, 6000);

// 4) Categorias: la misma ventana sirve para crear y para editar
var ventanaCategoria = document.getElementById('modalCategoria');
if (ventanaCategoria) {
  ventanaCategoria.addEventListener('show.bs.modal', function (evento) {
    var boton = evento.relatedTarget;
    var formulario = ventanaCategoria.querySelector('form');
    var base = formulario.dataset.base;
    var id = boton && boton.dataset ? boton.dataset.id : null;
    ventanaCategoria.querySelector('.modal-title').textContent = id ? 'Editar categoría' : 'Nueva categoría';
    formulario.setAttribute('action', id ? base + '/' + id : base);
    ventanaCategoria.querySelector('input[name="nombre"]').value = id ? boton.dataset.nombre : '';
  });
  ventanaCategoria.addEventListener('shown.bs.modal', function () {
    ventanaCategoria.querySelector('input[name="nombre"]').focus();
  });
}

// 5) Empleados: ventana para restablecer la contrasena de un empleado
var ventanaClave = document.getElementById('modalClave');
if (ventanaClave) {
  ventanaClave.addEventListener('show.bs.modal', function (evento) {
    var boton = evento.relatedTarget;
    var formulario = ventanaClave.querySelector('form');
    formulario.setAttribute('action', formulario.dataset.base + '/' + boton.dataset.id + '/clave');
    ventanaClave.querySelector('#claveNombre').textContent = boton.dataset.nombre;
    ventanaClave.querySelector('#claveNueva').value = '';
    ventanaClave.querySelector('#claveRepetir').value = '';
  });
  ventanaClave.addEventListener('shown.bs.modal', function () {
    ventanaClave.querySelector('#claveNueva').focus();
  });
}

// 6) Clientes: el texto de ayuda cambia segun el tipo de documento
var selectorDocumento = document.querySelector('select#tipoDocumento');
var ayudaDocumento = document.getElementById('ayudaDocumento');
if (selectorDocumento && ayudaDocumento) {
  var textos = {
    DNI: 'DNI: 8 dígitos.',
    RUC: 'RUC: 11 dígitos (empieza con 10, 15, 17 o 20).',
    CE: 'Carné de extranjería: 9 a 12 letras o números.'
  };
  var actualizarAyuda = function () {
    ayudaDocumento.textContent = textos[selectorDocumento.value] || '';
  };
  selectorDocumento.addEventListener('change', actualizarAyuda);
  actualizarAyuda();
}
