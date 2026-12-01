// Llamadas al servidor. Spring Security exige el token CSRF en los POST.
function meta(nombre) {
  const el = document.querySelector(`meta[name="${nombre}"]`);
  return el ? el.content : '';
}

async function pedir(url, opciones = {}) {
  const cabeceras = { Accept: 'application/json', ...(opciones.headers || {}) };
  if (opciones.method && opciones.method !== 'GET') {
    cabeceras['Content-Type'] = 'application/json';
    cabeceras[meta('csrf-header') || 'X-CSRF-TOKEN'] = meta('csrf-token');
  }
  let res;
  try {
    res = await fetch(url, { credentials: 'same-origin', ...opciones, headers: cabeceras });
  } catch {
    throw new Error('No se pudo conectar con el servidor. Revisa la red.');
  }
  // Si la sesion expiro, Spring redirige a la pagina de login (HTML)
  const tipo = res.headers.get('content-type') || '';
  if (res.redirected || (res.ok && !tipo.includes('json'))) {
    throw new Error('Tu sesión expiró. Recarga la página e inicia sesión de nuevo.');
  }
  const cuerpo = tipo.includes('json') ? await res.json() : null;
  if (!res.ok) {
    const e = new Error((cuerpo && cuerpo.mensaje) || `Error ${res.status}`);
    e.estado = res.status;
    throw e;
  }
  return cuerpo;
}

export const api = {
  productos: (q) => pedir(`/api/productos?q=${encodeURIComponent(q)}`),
  cliente: (tipo, numero) =>
    pedir(`/api/clientes/documento?tipo=${encodeURIComponent(tipo)}&numero=${encodeURIComponent(numero)}`),
  crearCliente: (c) => pedir('/api/clientes', { method: 'POST', body: JSON.stringify(c) }),
  registrarVenta: (v) => pedir('/api/ventas', { method: 'POST', body: JSON.stringify(v) })
};
