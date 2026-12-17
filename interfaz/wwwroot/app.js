'use strict';
const $ = s => document.querySelector(s);
const esc = v => String(v ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const fecha = v => new Date(v).toLocaleDateString('es-PE', { day: 'numeric', month: 'short', year: 'numeric' });
const hora = v => new Date(v).toLocaleString('es-PE', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit', hour12: false });

const TIPO = { pre: 'Prácticas preprofesionales', pro: 'Prácticas profesionales', emp: 'Empleo', vol: 'Voluntariado' };
const ESTADO = {
  postulado: 'Postulado', revision: 'En revisión', entrevista: 'Entrevista', aceptado: 'Aceptado', rechazado: 'Rechazado',
  retirado: 'Retirado', pendiente: 'Pendiente', verificada: 'Verificada', rechazada: 'Rechazada'
};
const ABIERTOS = ['postulado', 'revision', 'entrevista'];
const PANTALLAS = [['estudiante', 'Estudiante'], ['docente', 'Docente'], ['empresa', 'Empresa'], ['admin', 'Administrador'],
                   ['auditor', 'Auditor'], ['reportes', 'Reportes'], ['permisos', 'Permisos']];

let pantalla = 'estudiante', personas = [], elegido = {}, anteriores = [], turno = 0;

const estado = e => `<span class="estado ${esc(e)}">${esc(ESTADO[e] ?? e)}</span>`;
const vacio = t => `<p class="vacio">${t}</p>`;
const plural = (n, uno, varios) => `${n} ${n === 1 ? uno : varios}`;
const nivel = p => p.Rol === 'egresado' ? 'egresado' : `ciclo ${p.Ciclo}`;

async function pedir(ruta, cuerpo) {
  const r = await fetch('/api/' + ruta, cuerpo === undefined ? {} :
    { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(cuerpo) });
  const datos = await r.json().catch(() => null);
  if (!r.ok) throw new Error(datos?.error ?? `El servidor respondió ${r.status}`);
  return datos;
}

/* ---------- Panel: lo que pasó en la base ---------- */
const TITULO = { commit: 'COMMIT', rollback: 'ROLLBACK', denegado: 'PERMISO DENEGADO' };
const SENTIDO = {
  commit: 'Todo salió bien: los cambios quedaron guardados.',
  rollback: 'No se guardó ningún cambio de la operación.',
  denegado: 'El rol no tiene permiso. La operación ni siquiera empezó.'
};

function mostrarOperacion(o, nombre) {
  $('#operacion').innerHTML = `<div class="entra">
    <div class="veredicto ${o.resultado}"><strong>${TITULO[o.resultado]}</strong>${SENTIDO[o.resultado]}</div>
    ${o.error ? `<h3>Error ${o.error}</h3><p>${esc(o.mensaje)}</p>` : ''}
    <h3>Se ejecutó como <code>${esc(o.usuario)}</code></h3><pre>${esc(o.sql)}</pre>
    <h3>${o.filas.length ? 'Filas nuevas' : 'Filas nuevas: ninguna'}</h3>
    <ul class="filas">${o.filas.map(f => `<li><code>${esc(f.Tabla)}</code>${esc(f.Detalle)}</li>`).join('')}</ul></div>`;
  $('#anteriores').innerHTML = anteriores.length ? `<h3>Antes</h3><ol>${anteriores.map(a =>
    `<li><span>${esc(a.nombre)}</span><span>${TITULO[a.resultado]}</span></li>`).join('')}</ol>` : '';
  anteriores = [{ nombre, resultado: o.resultado }, ...anteriores].slice(0, 5);
  $('#panel').scrollTop = 0;
}

function panelInicial() {
  anteriores = [];
  $('#anteriores').innerHTML = '';
  $('#operacion').innerHTML = '<p>Haz una operación en la pantalla. Aquí verás el procedimiento que se ejecutó, si terminó en COMMIT o ROLLBACK y qué filas se guardaron.</p>';
}

async function operar(ruta, cuerpo, nombre, marca) {
  document.querySelectorAll('#vista button').forEach(b => { b.disabled = true; });
  try {
    const o = await pedir(ruta, cuerpo);
    mostrarOperacion(o, nombre);
    await dibujar();
    if (marca && o.resultado === 'commit') document.querySelector(`[data-fila="${marca}"]`)?.classList.add('cambio');
    if (matchMedia('(max-width:1080px)').matches) $('#panel').scrollIntoView({ block: 'start' });
  } catch (e) { fallo(e); }
}

/** Abre un diálogo y devuelve true si se aceptó. */
function dialogo(id) {
  const d = $(id);
  d.returnValue = 'no';
  d.showModal();
  return new Promise(listo => d.addEventListener('close', () => listo(d.returnValue === 'si'), { once: true }));
}

async function pedirMotivo(titulo) {
  const texto = $('#motivo-texto');
  $('#motivo-titulo').textContent = titulo;
  texto.value = '';
  const espera = dialogo('#motivo');
  texto.focus();
  return await espera ? texto.value : null;
}

/* ---------- Piezas ---------- */
const requisitos = o => [o.SoloEgresados ? 'solo egresados' : o.CicloMinimo ? `desde el ciclo ${o.CicloMinimo}` : 'cualquier ciclo', o.Carreras]
  .filter(Boolean).join(' · ');

const listaOfertas = (ofertas, boton, mias = []) => ofertas.length ? `<ul class="lista">${ofertas.map(o => `
  <li><div><h3>${esc(o.Titulo)}</h3>
    <p>${esc(o.Empresa)} · ${esc(TIPO[o.Tipo])} · ${esc(o.Modalidad)}${o.Pago ? ' · ' + esc(o.Pago) : ''}</p>
    <p>Pide: ${esc(requisitos(o))}</p>
    <p>${plural(o.Vacantes, 'vacante', 'vacantes')} · cierra el ${fecha(o.FechaLimite)}</p></div>
    <div class="botones">${mias.filter(p => p.OfertaId === o.OfertaId).map(p => estado(p.Estado)).join('')}<button data-hacer="postular" data-id="${o.OfertaId}">${boton}</button></div></li>`).join('')}</ul>`
  : vacio('No hay ofertas abiertas. Pulsa «Restaurar datos» para volver a los datos iniciales.');

const listaAvisos = avisos => `<div class="bloque"><h2>Notificaciones</h2>${avisos.length ? `<ul class="lista">${avisos.map(a =>
  `<li><div><strong>${esc(a.Titulo)}</strong><p>${esc(a.Cuerpo)}</p></div><p>${fecha(a.CreadoEn)}</p></li>`).join('')}</ul>` : vacio('Todavía no hay avisos.')}</div>`;

function selector(roles, texto, porCarrera) {
  const gente = personas.filter(p => roles.includes(p.Rol));
  const opcion = p => `<option value="${p.UsuarioId}" ${p.UsuarioId === elegido[pantalla] ? 'selected' : ''}>${esc(texto(p))}</option>`;
  const opciones = porCarrera ? [...new Set(gente.map(p => p.Carrera))].map(c =>
    `<optgroup label="${esc(c)}">${gente.filter(p => p.Carrera === c).map(opcion).join('')}</optgroup>`).join('') : gente.map(opcion).join('');
  return `<div class="quien"><label for="persona">Entrar como</label><select id="persona">${opciones}</select></div>`;
}

const tabla = (cabeceras, filas) => filas.length ? `<div class="desliza"><table>
  <thead><tr>${cabeceras.map(c => `<th>${c}</th>`).join('')}</tr></thead>
  <tbody>${filas.map(f => `<tr>${f.map((c, i) => `<td${i ? '' : ' class="fijo"'}>${c}</td>`).join('')}</tr>`).join('')}</tbody></table></div>` : vacio('Sin registros.');

/* ---------- Pantallas ---------- */
const VISTAS = {
  async estudiante() {
    const d = await pedir('estudiante/' + elegido.estudiante);
    const mia = p => `<li data-fila="p${p.PostulacionId}"><div><h3>${esc(p.Titulo)}</h3><p>${esc(p.Empresa)}</p></div>
      <div class="botones">${estado(p.Estado)}${ABIERTOS.includes(p.Estado) ? `<button class="suave" data-hacer="retirar" data-id="${p.PostulacionId}">Retirar</button>` : ''}</div>
      <div class="pasos ancho">${d.historial.filter(h => h.PostulacionId === p.PostulacionId).map(h =>
        `<span title="${esc(h.Nota)}">${esc(ESTADO[h.EstadoNuevo])} (${fecha(h.FechaHora)})</span>`).join('')}</div></li>`;
    return selector(['estudiante', 'egresado'], p => `${p.Nombre} · ${nivel(p)}${p.TieneCv ? '' : ' · sin CV'}`, true) +
      `<div class="bloque"><h2>Ofertas abiertas</h2><p>Puedes intentar postular a cualquiera: la base decide si cumples los requisitos.</p>${listaOfertas(d.ofertas, 'Postular', d.postulaciones)}</div>
      <div class="bloque"><h2>Mis postulaciones</h2>${d.postulaciones.length ? `<ul class="lista">${d.postulaciones.map(mia).join('')}</ul>` : vacio('Aún no has postulado a ninguna oferta.')}</div>` +
      listaAvisos(d.avisos);
  },

  async docente() {
    const d = await pedir('docente');
    return `<div class="bloque"><h2>Ofertas abiertas</h2><p>El docente puede consultarlas, pero no postular. Inténtalo: SQL Server lo detiene con un DENY.</p>${listaOfertas(d.ofertas, 'Intentar postular')}</div>
      <div class="bloque"><h2>Directorio</h2><p>Sale de una vista que no incluye teléfono, CV ni contraseña.</p>
      ${tabla(['Nombre', 'Carrera', 'Ciclo', 'Correo'], d.directorio.map(u => [esc(u.Nombre), esc(u.Carrera), u.Ciclo ?? 'Egresado', esc(u.Correo)]))}</div>`;
  },

  async empresa() {
    const d = await pedir('empresa/' + elegido.empresa), e = d.empresa ?? {};
    const boton = (p, est, texto, clase) => `<button class="${clase}" data-hacer="estado" data-estado="${est}" data-id="${p.PostulacionId}">${texto}</button>`;
    const fila = p => `<li data-fila="p${p.PostulacionId}"><div><h3>${esc(p.Postulante)}</h3><p>${esc(p.Carrera)} · ${nivel(p)} · postuló el ${fecha(p.CreadoEn)}</p></div>
      ${estado(p.Estado)}${ABIERTOS.includes(p.Estado) ? `<div class="botones ancho">${boton(p, 'revision', 'Pasar a revisión', 'suave')}${boton(p, 'entrevista', 'Citar a entrevista', 'suave')}${boton(p, 'aceptado', 'Aceptar', '')}${boton(p, 'rechazado', 'Rechazar', 'peligro')}</div>` : ''}</li>`;
    const oferta = o => {
      const suyos = d.postulantes.filter(p => p.OfertaId === o.OfertaId);
      const abiertos = suyos.filter(p => ABIERTOS.includes(p.Estado)), cerrados = suyos.filter(p => !ABIERTOS.includes(p.Estado));
      return `<div class="oferta"><h3>${esc(o.Titulo)}</h3><span>${o.Aceptados} de ${plural(o.Vacantes, 'vacante cubierta', 'vacantes cubiertas')} · ${!o.Activa ? 'convocatoria cerrada' : (new Date(o.FechaLimite) < new Date().setHours(0, 0, 0, 0) ? 'cerró el ' : 'cierra el ') + fecha(o.FechaLimite)}</span></div>
        ${abiertos.length ? `<ul class="lista">${abiertos.map(fila).join('')}</ul>` : vacio('Nadie en proceso.')}
        ${cerrados.length ? `<details><summary>Ver ${plural(cerrados.length, 'proceso terminado', 'procesos terminados')}</summary><ul class="lista">${cerrados.map(fila).join('')}</ul></details>` : ''}`;
    };
    return selector(['empresa'], p => `${p.Nombre} · ${p.Empresa}`) +
      `<div class="bloque"><h2>${esc(e.Empresa)} ${estado(e.Estado)}</h2>
        <p>${e.NotaRevision ? 'Nota de la revisión: ' + esc(e.NotaRevision) : `${plural(e.PracticantesHistoricos ?? 0, 'persona aceptada', 'personas aceptadas')} hasta hoy. La empresa solo ve a sus propios postulantes.`}</p>
        ${d.ofertas.map(oferta).join('') || vacio('Esta empresa todavía no tiene ofertas.')}</div>` + listaAvisos(d.avisos);
  },

  async admin() {
    const d = await pedir('admin');
    return `<div class="bloque"><h2>Empresas</h2><p>Solo las verificadas muestran sus ofertas. Antes de verificar, la base comprueba que el RUC sea válido.</p><ul class="lista">${d.map(e => `
      <li data-fila="e${e.EmpresaId}"><div><h3>${esc(e.NombreCorto)}</h3><p>${esc(e.Sector)} · representa ${esc(e.RepNombre)}</p>
        <p>RUC ${esc(e.Ruc)} · ${plural(e.OfertasActivas, 'oferta activa', 'ofertas activas')}</p>${e.NotaRevision ? `<p>Nota: ${esc(e.NotaRevision)}</p>` : ''}</div>
        ${estado(e.Estado)}<div class="botones ancho"><button data-hacer="verificar" data-estado="verificada" data-id="${e.EmpresaId}">Verificar</button>
        <button class="peligro" data-hacer="verificar" data-estado="rechazada" data-id="${e.EmpresaId}">Rechazar</button></div></li>`).join('')}</ul></div>`;
  },

  async auditor() {
    const d = await pedir('auditoria'), ultimo = d.postulaciones[0]?.HistorialId ?? 0;
    const cambio = h => `${h.EstadoAnterior ? esc(ESTADO[h.EstadoAnterior]) + ' → ' : ''}${esc(ESTADO[h.EstadoNuevo])}`;
    const quien = x => x.UsuarioAppId ? 'N.º ' + x.UsuarioAppId : 'Sin usuario';
    return `<div class="bloque"><h2>¿Se puede borrar el historial?</h2><p>Hay dos barreras: al auditor lo frena su permiso; al dueño de la base, el trigger INSTEAD OF.</p>
        <div class="botones"><button class="peligro" data-hacer="alterar" data-rol="auditor" data-id="${ultimo}">Borrar como auditor</button>
        <button class="peligro" data-hacer="alterar" data-rol="dueno" data-id="${ultimo}">Borrar como dueño de la base</button></div></div>
      <div class="bloque"><h2>Cambios en las postulaciones</h2><p>Los últimos 40. Los escribe un trigger, no la interfaz.</p>
        ${tabla(['Cuándo', 'Postulación', 'Cambio', 'Nota', 'Usuario'], d.postulaciones.map(h => [hora(h.FechaHora), `N.º ${h.PostulacionId} · ${esc(h.Titulo)}`, cambio(h), esc(h.Nota), quien(h)]))}</div>
      <div class="bloque"><h2>Operaciones que fallaron</h2><p>Se registran después del ROLLBACK, para que no se pierdan.</p>
        ${tabla(['Cuándo', 'Procedimiento', 'Error', 'Regla que se rompió', 'Usuario'], d.errores.map(x => [hora(x.FechaHora), `<code>${esc(x.Procedimiento)}</code>`, x.NumeroError, esc(x.Mensaje), quien(x)]))}</div>
      <div class="bloque"><h2>Cambios en las empresas</h2>
        ${tabla(['Cuándo', 'Empresa', 'Cambio', 'Nota', 'Usuario'], d.empresas.map(h => [hora(h.FechaHora), esc(h.Empresa), cambio(h), esc(h.Nota), quien(h)]))}</div>`;
  },

  async reportes() {
    const d = await pedir('reportes');
    const barras = (filas, nombre, valor, texto, ayuda) => {
      const max = Math.max(...filas.map(valor), 1);
      return `<div class="barras">${filas.map(f => `<span>${nombre(f)}</span><div title="${esc(ayuda(f))}"><i style="width:${valor(f) / max * 65}%"></i><b>${texto(f)}</b></div>`).join('')}</div>`;
    };
    const paso = f => f.Cambio.split(' → ').map(e => ESTADO[e] ?? e).join(' → ');
    const maxMes = Math.max(...d.meses.map(m => m.Postulaciones), 1);
    return `<div class="reportes">
      <div class="bloque"><h2>Empresas con más postulaciones</h2><p>CTE con <code>RANK()</code> y porcentaje con <code>SUM() OVER ()</code>.</p>
        ${barras(d.empresas, f => `${f.Puesto}.º ${esc(f.Empresa)}`, f => f.Postulaciones, f => `${f.Postulaciones} (${f.Pct ?? 0} %)`, f => `${f.Empresa}: ${f.Postulaciones} postulaciones`)}</div>
      <div class="bloque"><h2>Días promedio entre etapas</h2><p><code>LAG()</code> compara cada paso de la auditoría con el anterior.</p>
        ${barras(d.tiempos, f => esc(paso(f)), f => f.Dias, f => `${f.Dias}`, f => `Promedio de ${f.Casos} casos`)}</div>
      <div class="bloque todo"><h2>Postulaciones por mes</h2><p>El acumulado se calcula con <code>SUM() OVER (ORDER BY mes)</code>.</p>
        <div class="columnas">${d.meses.map(m => `<div title="${m.Postulaciones} en el mes, ${m.Acumulado} acumuladas"><b>${m.Postulaciones}</b><i style="height:${m.Postulaciones / maxMes * 85}%"></i></div>`).join('')}</div>
        <div class="ejes">${d.meses.map(m => `<span>${new Date(m.Mes).toLocaleDateString('es-PE', { month: 'short', year: '2-digit' })}<br>Van ${m.Acumulado}</span>`).join('')}</div></div>
      <div class="bloque todo"><h2>Hasta dónde llega cada carrera</h2><p>Dos CTE seguidas y <code>DENSE_RANK()</code> por tasa de aceptación.</p>
        <div class="desliza"><table><thead><tr><th>Puesto</th><th>Carrera</th><th class="n">Postularon</th><th class="n">Revisión</th><th class="n">Entrevista</th><th class="n">Aceptados</th><th class="n">Tasa</th></tr></thead>
        <tbody>${d.carreras.map(c => `<tr><td>${c.Puesto}.º</td><td>${esc(c.Carrera)}</td><td class="n">${c.Postularon}</td><td class="n">${c.Revision}</td><td class="n">${c.Entrevista}</td><td class="n">${c.Aceptados}</td><td class="n">${(100 * c.Aceptados / c.Postularon).toFixed(1)} %</td></tr>`).join('')}</tbody></table></div></div></div>`;
  },

  async permisos() {
    const d = await pedir('permisos', {});
    return `<div class="bloque"><h2>Qué puede hacer cada rol</h2><p>No es una tabla escrita a mano: cada celda acaba de ejecutarse en SQL Server con ese rol.</p>
      <div class="desliza"><table class="matriz"><thead><tr><th>Intento</th>${d[0].celdas.map(c => `<th>${PANTALLAS.find(p => p[0] === c.rol)[1]}</th>`).join('')}</tr></thead>
      <tbody>${d.map(f => `<tr><td><b>${esc(f.texto)}</b><code>${esc(f.sql)}</code></td>${f.celdas.map(c =>
        `<td class="${c.permitido ? 'si' : 'no'}" title="${esc(c.mensaje ?? 'Permitido')}">${c.permitido ? 'Permitido' : 'Bloqueado'}</td>`).join('')}</tr>`).join('')}</tbody></table></div></div>
      <button class="suave" data-hacer="repetir">Probar otra vez</button>
      <p class="nota" style="margin-top:12px">Pasa el cursor sobre una celda bloqueada para leer el mensaje de SQL Server.</p>`;
  }
};

/* ---------- Arranque y eventos ---------- */
function fallo(e) {
  $('#vista').innerHTML = `<div class="bloque"><h2>No se pudo leer la base</h2><p>${esc(e.message)}</p>
    <p>Comprueba que el servicio de SQL Server esté iniciado. Si la base no existe o le faltan procedimientos, pulsa «Restaurar datos».</p>
    <button data-hacer="reintentar">Reintentar</button></div>`;
}

async function dibujar() {
  const mio = ++turno;
  $('#pestanas').innerHTML = PANTALLAS.map(([id, t]) => `<button data-pantalla="${id}" ${id === pantalla ? 'aria-current="page"' : ''}>${t}</button>`).join('');
  try {
    const html = await VISTAS[pantalla]();
    if (mio === turno) $('#vista').innerHTML = html;
  } catch (e) { if (mio === turno) fallo(e); }
}

async function iniciar() {
  try {
    const s = await pedir('estado');
    if (!s.datos.Lista) throw new Error('A la base le faltan los procedimientos de la interfaz (sql/10_procedimientos_consulta.sql).');
    personas = await pedir('personas');
    const primero = f => personas.find(f)?.UsuarioId;
    elegido = {
      estudiante: primero(p => p.Rol === 'egresado' && p.TieneCv && p.Carrera.startsWith('Contab')) ?? primero(p => p.Rol === 'estudiante'),
      empresa: primero(p => p.Rol === 'empresa' && p.Empresa.startsWith('Castañas')) ?? primero(p => p.Rol === 'empresa'),
      docente: primero(p => p.Rol === 'docente'),
      admin: primero(p => p.Rol === 'admin')
    };
    $('#conexion').textContent = `Conectada a ${s.baseDatos} en ${s.servidor}`;
    $('#conexion').className = 'si';
    await dibujar();
  } catch (e) {
    $('#conexion').textContent = 'Sin conexión con la base';
    $('#conexion').className = 'no';
    fallo(e);
  }
}

$('#pestanas').addEventListener('click', e => {
  const b = e.target.closest('[data-pantalla]');
  if (!b) return;
  pantalla = b.dataset.pantalla;
  dibujar();
  scrollTo(0, 0);
});

$('#vista').addEventListener('change', e => {
  if (e.target.id === 'persona') { elegido[pantalla] = Number(e.target.value); dibujar(); }
});

$('#vista').addEventListener('click', async e => {
  const b = e.target.closest('[data-hacer]');
  if (!b) return;
  const id = Number(b.dataset.id), est = b.dataset.estado;
  switch (b.dataset.hacer) {
    case 'postular': return operar('postular', { actorId: elegido[pantalla], objetivoId: id, rol: pantalla }, 'Postular');
    case 'retirar': return operar('retirar', { actorId: elegido.estudiante, objetivoId: id }, 'Retirar postulación', 'p' + id);
    case 'estado': {
      const nota = est === 'rechazado' ? await pedirMotivo('Rechazar postulación') : '';
      if (nota !== null) operar('cambiar-estado', { actorId: elegido.empresa, objetivoId: id, estado: est, nota }, `Pasar a «${ESTADO[est]}»`, 'p' + id);
      return;
    }
    case 'verificar': {
      const nota = est === 'rechazada' ? await pedirMotivo('Rechazar empresa') : '';
      if (nota !== null) operar('verificar', { actorId: elegido.admin, objetivoId: id, estado: est, nota }, est === 'verificada' ? 'Verificar empresa' : 'Rechazar empresa', 'e' + id);
      return;
    }
    case 'alterar': return operar('alterar-auditoria', { objetivoId: id, rol: b.dataset.rol }, 'Borrar historial');
    case 'repetir': return dibujar();
    case 'reintentar': return iniciar();
  }
});

$('#restaurar').addEventListener('click', async e => {
  if (!await dialogo('#confirmar')) return;
  const b = e.target;
  b.disabled = true;
  b.textContent = 'Restaurando…';
  try { await pedir('restaurar', {}); panelInicial(); await iniciar(); }
  catch (x) { fallo(x); }
  b.disabled = false;
  b.textContent = 'Restaurar datos';
});

panelInicial();
iniciar();
