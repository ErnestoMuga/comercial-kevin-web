import React, { useEffect, useMemo, useRef, useState } from 'react';
import { api } from './api.js';

const dinero = (n) => 'S/ ' + Number(n || 0).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const redondear = (n) => Math.round((n + Number.EPSILON) * 100) / 100;
const MEDIOS = [
  { id: 'EFECTIVO', texto: 'Efectivo', icono: 'bi-cash-coin' },
  { id: 'TARJETA', texto: 'Tarjeta', icono: 'bi-credit-card' },
  { id: 'YAPE_PLIN', texto: 'Yape / Plin', icono: 'bi-phone' },
  { id: 'TRANSFERENCIA', texto: 'Transferencia', icono: 'bi-bank' }
];

export default function App() {
  const [carrito, setCarrito] = useState([]);       // [{producto, cantidad(texto)}]
  const [cliente, setCliente] = useState(null);
  const [tipoComp, setTipoComp] = useState('BOLETA');
  const [medio, setMedio] = useState('EFECTIVO');
  const [recibido, setRecibido] = useState('');
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);
  const [resultado, setResultado] = useState(null);

  // ---- cantidades y totales (solo para mostrar; Oracle calcula los valores oficiales) ----
  const lineas = useMemo(() => carrito.map((l) => {
    const cant = parseFloat(String(l.cantidad).replace(',', '.'));
    const valida = Number.isFinite(cant) && cant > 0
      && (l.producto.unidad === 'KG' || Number.isInteger(cant))
      && cant <= Number(l.producto.stockActual);
    return { ...l, cant, valida, importe: valida ? redondear(cant * Number(l.producto.precio)) : 0 };
  }), [carrito]);
  const total = redondear(lineas.reduce((s, l) => s + l.importe, 0));
  const igv = redondear(total / 1.18 * 0.18);
  const montoRecibido = parseFloat(String(recibido).replace(',', '.'));
  const vuelto = medio === 'EFECTIVO' && Number.isFinite(montoRecibido) ? redondear(montoRecibido - total) : null;

  // La factura solo se emite a clientes con RUC
  useEffect(() => {
    if (tipoComp === 'FACTURA' && (!cliente || cliente.tipoDocumento !== 'RUC')) setTipoComp('BOLETA');
  }, [cliente, tipoComp]);

  const todoValido = lineas.length > 0 && lineas.every((l) => l.valida) && cliente
    && (medio !== 'EFECTIVO' || (Number.isFinite(montoRecibido) && montoRecibido >= total));

  function agregar(producto) {
    setError('');
    setCarrito((actual) => {
      const existe = actual.find((l) => l.producto.id === producto.id);
      if (existe) {
        if (producto.unidad === 'KG') return actual;
        return actual.map((l) => l.producto.id === producto.id
          ? { ...l, cantidad: String(Math.floor(parseFloat(l.cantidad) || 0) + 1) } : l);
      }
      return [...actual, { producto, cantidad: '1' }];
    });
  }
  const cambiarCantidad = (id, cantidad) =>
    setCarrito((a) => a.map((l) => (l.producto.id === id ? { ...l, cantidad } : l)));
  const quitar = (id) => setCarrito((a) => a.filter((l) => l.producto.id !== id));

  async function cobrar() {
    setError('');
    setEnviando(true);
    try {
      const r = await api.registrarVenta({
        idCliente: cliente.id,
        tipoComprobante: tipoComp,
        medioPago: medio,
        montoRecibido: medio === 'EFECTIVO' ? montoRecibido : null,
        items: lineas.map((l) => ({ idProducto: l.producto.id, cantidad: l.cant }))
      });
      setResultado(r);
    } catch (e) {
      setError(e.message);
    } finally {
      setEnviando(false);
    }
  }

  function nuevaVenta() {
    setCarrito([]); setCliente(null); setTipoComp('BOLETA'); setMedio('EFECTIVO');
    setRecibido(''); setError(''); setResultado(null);
  }

  return (
    <div>
      <div className="mb-3">
        <h1 className="h3 mb-0">Nueva venta</h1>
        <p className="text-secondary mb-0">Busca productos, identifica al cliente y cobra</p>
      </div>

      <div className="row g-3">
        <div className="col-xl-7">
          <Catalogo onElegir={agregar} />
        </div>
        <div className="col-xl-5">
          <ClienteBox cliente={cliente} onCambio={setCliente} />
          <Carrito lineas={lineas} onCantidad={cambiarCantidad} onQuitar={quitar} />

          <div className="k-card p-3 mt-3">
            <div className="d-flex justify-content-between text-secondary small"><span>Subtotal</span><span>{dinero(total - igv)}</span></div>
            <div className="d-flex justify-content-between text-secondary small"><span>IGV 18% (incluido)</span><span>{dinero(igv)}</span></div>
            <div className="d-flex justify-content-between align-items-baseline mt-1">
              <span className="fw-semibold">Total a pagar</span>
              <span className="venta-total">{dinero(total)}</span>
            </div>

            <hr />
            <div className="btn-group w-100 mb-3" role="group" aria-label="Comprobante">
              <button type="button" className={'btn ' + (tipoComp === 'BOLETA' ? 'btn-primary' : 'btn-outline-secondary')}
                onClick={() => setTipoComp('BOLETA')}>Boleta</button>
              <button type="button" className={'btn ' + (tipoComp === 'FACTURA' ? 'btn-primary' : 'btn-outline-secondary')}
                disabled={!cliente || cliente.tipoDocumento !== 'RUC'}
                title="La factura solo se emite a clientes con RUC"
                onClick={() => setTipoComp('FACTURA')}>Factura</button>
            </div>

            <div className="row g-2 mb-3">
              {MEDIOS.map((m) => (
                <div className="col-6" key={m.id}>
                  <button type="button" className={'btn w-100 ' + (medio === m.id ? 'btn-primary' : 'btn-outline-secondary')}
                    onClick={() => setMedio(m.id)}>
                    <i className={'bi me-1 ' + m.icono}></i>{m.texto}
                  </button>
                </div>
              ))}
            </div>

            {medio === 'EFECTIVO' && (
              <div className="row g-2 align-items-end mb-3">
                <div className="col-7">
                  <label className="form-label small text-secondary mb-1" htmlFor="recibido">Monto recibido</label>
                  <div className="input-group">
                    <span className="input-group-text">S/</span>
                    <input id="recibido" className="form-control" inputMode="decimal" value={recibido}
                      onChange={(e) => setRecibido(e.target.value)} placeholder="0.00" />
                  </div>
                </div>
                <div className="col-5 text-end">
                  <div className="small text-secondary">Vuelto</div>
                  <div className={'fw-bold fs-5 ' + (vuelto !== null && vuelto < 0 ? 'text-danger' : '')}>
                    {vuelto === null || vuelto < 0 ? '—' : dinero(vuelto)}
                  </div>
                </div>
              </div>
            )}

            {error && <div className="alert alert-danger py-2 small" role="alert"><i className="bi bi-exclamation-triangle me-1"></i>{error}</div>}

            <button type="button" className="btn btn-primary btn-lg w-100" disabled={!todoValido || enviando} onClick={cobrar}>
              {enviando ? 'Registrando…' : <><i className="bi bi-check2-circle me-1"></i>Cobrar {dinero(total)}</>}
            </button>
            {!cliente && lineas.length > 0 && <div className="small text-secondary mt-2">Identifica al cliente para poder cobrar.</div>}
          </div>
        </div>
      </div>

      {resultado && <ModalTicket r={resultado} cerrar={nuevaVenta} />}
    </div>
  );
}

/* ------------------------------ Catálogo ------------------------------ */
function Catalogo({ onElegir }) {
  const [q, setQ] = useState('');
  const [lista, setLista] = useState([]);
  const [cargando, setCargando] = useState(true);
  const [error, setError] = useState('');
  const entrada = useRef(null);

  useEffect(() => {
    let vigente = true;
    setCargando(true);
    const t = setTimeout(() => {
      api.productos(q)
        .then((d) => { if (vigente) { setLista(d); setError(''); } })
        .catch((e) => { if (vigente) setError(e.message); })
        .finally(() => { if (vigente) setCargando(false); });
    }, 250);
    return () => { vigente = false; clearTimeout(t); };
  }, [q]);

  // Enter: si el texto coincide con un código exacto (o hay un solo resultado), lo agrega
  function alEnter(e) {
    if (e.key !== 'Enter') return;
    const exacto = lista.find((p) => p.codigo.toLowerCase() === q.trim().toLowerCase()) || (lista.length === 1 ? lista[0] : null);
    if (exacto && exacto.stockActual > 0) { onElegir(exacto); setQ(''); }
  }

  return (
    <div className="k-card p-3">
      <div className="input-group mb-3">
        <span className="input-group-text"><i className="bi bi-search"></i></span>
        <input ref={entrada} autoFocus className="form-control form-control-lg" type="search" value={q}
          placeholder="Buscar por código o nombre (Enter agrega)" onChange={(e) => setQ(e.target.value)} onKeyDown={alEnter} />
      </div>
      {error && <div className="alert alert-danger py-2 small">{error}</div>}
      <div className="row g-2 catalogo">
        {lista.map((p) => {
          const agotado = Number(p.stockActual) <= 0;
          return (
            <div className="col-sm-6 col-md-4" key={p.id}>
              <button type="button" className="producto-tarjeta" disabled={agotado} onClick={() => onElegir(p)}>
                <span className="small text-secondary">{p.codigo} · {p.categoria}</span>
                <span className="fw-semibold d-block">{p.nombre}</span>
                <span className="d-flex justify-content-between align-items-end mt-1">
                  <span className="fw-bold text-primary">{dinero(p.precio)}<small className="text-secondary fw-normal"> /{p.unidad}</small></span>
                  <span className={'badge ' + (agotado ? 'text-bg-danger' : p.bajoStock ? 'text-bg-warning' : 'text-bg-light border')}>
                    {agotado ? 'Agotado' : `Stock ${Number(p.stockActual)}`}
                  </span>
                </span>
              </button>
            </div>
          );
        })}
        {!cargando && lista.length === 0 && !error && (
          <div className="col-12 text-center text-secondary py-4">No se encontraron productos.</div>
        )}
      </div>
    </div>
  );
}

/* ------------------------------ Cliente ------------------------------ */
function ClienteBox({ cliente, onCambio }) {
  const [tipo, setTipo] = useState('DNI');
  const [numero, setNumero] = useState('');
  const [msg, setMsg] = useState('');
  const [nuevo, setNuevo] = useState(null); // formulario de registro rápido
  const [ocupado, setOcupado] = useState(false);

  async function buscar() {
    setMsg(''); setNuevo(null);
    if (!numero.trim()) { setMsg('Escribe el número de documento.'); return; }
    setOcupado(true);
    try {
      onCambio(await api.cliente(tipo, numero.trim()));
    } catch (e) {
      if (e.estado === 404) {
        setMsg('No está registrado. Puedes registrarlo ahora.');
        setNuevo({ nombre: '', telefono: '', direccion: '' });
      } else setMsg(e.message);
    } finally { setOcupado(false); }
  }

  async function registrar() {
    setMsg(''); setOcupado(true);
    try {
      onCambio(await api.crearCliente({ tipo, numero: numero.trim(), ...nuevo }));
      setNuevo(null);
    } catch (e) { setMsg(e.message); }
    finally { setOcupado(false); }
  }

  if (cliente) {
    return (
      <div className="k-card p-3 mb-3 d-flex justify-content-between align-items-start gap-2">
        <div>
          <div className="small text-secondary">Cliente</div>
          <div className="fw-semibold">{cliente.nombre}</div>
          <div className="small text-secondary">{cliente.tipoDocumento} {cliente.numeroDocumento}</div>
        </div>
        <button className="btn btn-sm btn-outline-secondary" onClick={() => { onCambio(null); setNumero(''); }}>Cambiar</button>
      </div>
    );
  }

  return (
    <div className="k-card p-3 mb-3">
      <div className="small text-secondary mb-1">Cliente (obligatorio)</div>
      <div className="input-group">
        <select className="form-select flex-grow-0 cliente-tipo" value={tipo} onChange={(e) => { setTipo(e.target.value); setNuevo(null); setMsg(''); }}>
          <option value="DNI">DNI</option><option value="RUC">RUC</option><option value="CE">CE</option>
        </select>
        <input className="form-control" inputMode="numeric" placeholder="Número de documento" value={numero}
          onChange={(e) => setNumero(e.target.value)} onKeyDown={(e) => e.key === 'Enter' && buscar()} />
        <button className="btn btn-primary" disabled={ocupado} onClick={buscar}>Buscar</button>
      </div>
      {msg && <div className="small text-secondary mt-2">{msg}</div>}
      {nuevo && (
        <div className="mt-2 d-grid gap-2">
          <input className="form-control" placeholder={tipo === 'RUC' ? 'Razón social' : 'Nombres y apellidos'} value={nuevo.nombre}
            onChange={(e) => setNuevo({ ...nuevo, nombre: e.target.value })} />
          <div className="row g-2">
            <div className="col-5"><input className="form-control" placeholder="Teléfono" value={nuevo.telefono}
              onChange={(e) => setNuevo({ ...nuevo, telefono: e.target.value })} /></div>
            <div className="col-7"><input className="form-control" placeholder="Dirección" value={nuevo.direccion}
              onChange={(e) => setNuevo({ ...nuevo, direccion: e.target.value })} /></div>
          </div>
          <button className="btn btn-outline-primary" disabled={ocupado || !nuevo.nombre.trim()} onClick={registrar}>
            Registrar y usar este cliente
          </button>
        </div>
      )}
    </div>
  );
}

/* ------------------------------ Carrito ------------------------------ */
function Carrito({ lineas, onCantidad, onQuitar }) {
  return (
    <div className="k-card">
      <div className="px-3 pt-3 fw-semibold">Productos de la venta <span className="badge text-bg-light border">{lineas.length}</span></div>
      {lineas.length === 0 ? (
        <div className="text-center text-secondary py-4 small"><i className="bi bi-cart fs-3 d-block mb-1"></i>Aún no agregaste productos.</div>
      ) : (
        <ul className="list-group list-group-flush carrito">
          {lineas.map((l) => (
            <li className="list-group-item" key={l.producto.id}>
              <div className="d-flex justify-content-between gap-2">
                <div>
                  <div className="fw-semibold">{l.producto.nombre}</div>
                  <div className="small text-secondary">{dinero(l.producto.precio)} / {l.producto.unidad}</div>
                </div>
                <button className="btn btn-sm btn-link text-danger p-0 align-self-start" title="Quitar" onClick={() => onQuitar(l.producto.id)}>
                  <i className="bi bi-x-lg"></i>
                </button>
              </div>
              <div className="d-flex justify-content-between align-items-center mt-1">
                <div className="input-group input-group-sm cantidad">
                  <input className={'form-control text-end ' + (l.valida ? '' : 'is-invalid')} inputMode="decimal"
                    value={l.cantidad} onChange={(e) => onCantidad(l.producto.id, e.target.value)} aria-label="Cantidad" />
                  <span className="input-group-text">{l.producto.unidad}</span>
                </div>
                <div className="fw-semibold">{dinero(l.importe)}</div>
              </div>
              {!l.valida && (
                <div className="small text-danger mt-1">
                  {l.producto.unidad !== 'KG' && !Number.isInteger(l.cant) ? 'Este producto se vende por unidad entera.'
                    : l.cant > Number(l.producto.stockActual) ? `Solo hay ${Number(l.producto.stockActual)} en stock.` : 'Cantidad no válida.'}
                </div>
              )}
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}

/* ------------------------------ Ticket ------------------------------ */
function ModalTicket({ r, cerrar }) {
  return (
    <>
      <div className="modal d-block" tabIndex="-1" role="dialog" aria-modal="true">
        <div className="modal-dialog modal-dialog-centered modal-dialog-scrollable">
          <div className="modal-content">
            <div className="modal-header">
              <h2 className="modal-title h5"><i className="bi bi-check-circle-fill text-success me-2"></i>Venta registrada</h2>
            </div>
            <div className="modal-body">
              <p className="mb-2">Comprobante <strong>{r.serie}-{String(r.numero).padStart(8, '0')}</strong> por <strong>{dinero(r.total)}</strong>.</p>
              <pre className="k-ticket" id="ticket-impresion">{r.ticket}</pre>
            </div>
            <div className="modal-footer">
              <a className="btn btn-outline-primary" href={`/ventas/${r.idVenta}/comprobante`} target="_blank" rel="noreferrer">
                <i className="bi bi-file-earmark-text me-1"></i>Comprobante A4
              </a>
              <button className="btn btn-outline-secondary" onClick={() => window.print()}><i className="bi bi-printer me-1"></i>Ticket</button>
              <button className="btn btn-primary" onClick={cerrar}>Nueva venta</button>
            </div>
          </div>
        </div>
      </div>
      <div className="modal-backdrop show"></div>
    </>
  );
}
