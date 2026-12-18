'use strict';
const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
const esc = v => String(v ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const fecha = v => new Date(v).toLocaleDateString('es-PE', { day: 'numeric', month: 'short' });
const hora = v => new Date(v).toLocaleString('es-PE', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit', hour12: false });
const plural = (n, uno, varios) => `${n} ${n === 1 ? uno : varios}`;
const sinTildes = t => t.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();

const TIPO = { pre: 'Prácticas preprofesionales', pro: 'Prácticas profesionales', emp: 'Empleo', vol: 'Voluntariado' };
const ESTADO = {
  postulado: 'Postulado', revision: 'En revisión', entrevista: 'Entrevista', aceptado: 'Aceptado', rechazado: 'Rechazado',
  retirado: 'Retirado', pendiente: 'Pendiente', verificada: 'Verificada', rechazada: 'Rechazada'
};
const ABIERTOS = ['postulado', 'revision', 'entrevista'];

/* ---------- Iconos ---------- */
const TRAZO = {
  estudiante: '<path d="M2 9l10-5 10 5-10 5z"/><path d="M6 11.5V17c3 2.5 9 2.5 12 0v-5.500M22 9v6"/>',
  docente: '<path d="M12 6c-3-2-6-2-9-1v14c3-1 6-1 9 1 3-2 6-2 9-1V5c-3-1-6-1-9 1zM12 6v14"/>',
  empresa: '<path d="M3 8h18v12H3zM8 8V5a1 1 0 0 1 1-1h6a1 1 0 0 1 1 1v3M3 13h18M12 12v2"/>',
  admin: '<path d="M12 3l8 3v6c0 5-3.500 8-8 9-4.500-1-8-4-8-9V6z"/><path d="M8.500 12l2.500 2.500 4.500-5"/>',
  auditor: '<circle cx="10.500" cy="10.500" r="6.500"/><path d="M15.500 15.500L21 21M8 10.500h5M10.500 8v5"/>',
  reportes: '<path d="M4 20V11M10 20V4M16 20v-6M21 20H3"/>',
  permisos: '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
  si: '<path d="M5 13l4.500 4.500L19 7"/>', no: '<path d="M6 6l12 12M18 6L6 18"/>', nada: '<path d="M7 12h10"/>',
  aviso: '<path d="M6 16V11a6 6 0 0 1 12 0v5l2 2H4zM10 21h4"/>'
};
const icono = n => `<svg class="i" viewBox="0 0 24 24" aria-hidden="true">${TRAZO[n]}</svg>`;

const ROL = { estudiante: 'Estudiante', egresado: 'Egresado', docente: 'Docente', empresa: 'Empresa', admin: 'Administrador', auditor: 'Auditor' };
const PANTALLAS = { estudiante: 'Ofertas', docente: 'Ofertas', empresa: 'Postulantes', admin: 'Empresas', auditor: 'Auditoría', reportes: 'Reportes', permisos: 'Permisos' };
// Solo ordena el menú: el servidor y la base vuelven a comprobar el rol en cada petición
const VE = { estudiante: ['estudiante'], egresado: ['estudiante'], docente: ['docente'], empresa: ['empresa'],
             admin: ['admin', 'reportes', 'permisos'], auditor: ['auditor', 'permisos'] };

let pantalla = '', yo = null, operaciones = [], turno = 0;
// Lo que la persona eligió en cada pantalla: se conserva al volver a dibujar
const vista = { ofertas: 'todas', registro: 'postulaciones', oferta: 0, celda: null };

/* ---------- Piezas ---------- */
const estado = e => `<span class="estado ${esc(e)}">${esc(ESTADO[e] ?? e)}</span>`;
const vacio = t => `<p class="vacio">${t}</p>`;
const nivel = p => p.Rol === 'egresado' ? 'egresado' : `ciclo ${p.Ciclo}`;
const iniciales = t => t.split(/\s+/).filter(p => /^[A-ZÁÉÍÓÚÑ]/.test(p)).slice(0, 2).map(p => p[0]).join('');
const logo = t => `<span class="logo t${[...t].reduce((n, c) => n + c.charCodeAt(0), 0) % 4}" aria-hidden="true">${esc(iniciales(t))}</span>`;
const check = (ok, texto) => `<li class="${ok ? 'bien' : 'mal'}">${icono(ok ? 'si' : 'no')}<span>${esc(texto)}</span></li>`;
const segmento = (grupo, actual, opciones) => `<div class="segmento">${opciones.map(([v, t]) =>
  `<button data-hacer="elegir" data-grupo="${grupo}" data-valor="${v}" aria-pressed="${v === actual}">${t}</button>`).join('')}</div>`;
const titulo = (t, ayuda = '', extra = '') => `<div class="titulo"><div><h2>${t}</h2>${ayuda ? `<p>${ayuda}</p>` : ''}</div>${extra}</div>`;

const tabla = (cabeceras, filas) => filas.length ? `<div class="caja desliza"><table>
  <thead><tr>${cabeceras.map(c => `<th>${c}</th>`).join('')}</tr></thead>
  <tbody>${filas.map(f => `<tr data-buscable>${f.map((c, i) => `<td${i ? '' : ' class="fijo"'}>${c}</td>`).join('')}</tr>`).join('')}</tbody></table></div>` : vacio('Sin registros.');
const buscador = t => `<input id="buscar" type="search" placeholder="${t}" aria-label="${t}">`;

const avisos = lista => `<section>${titulo('Notificaciones')}${lista.length ? `<ul class="avisos">${lista.map(a =>
  `<li>${icono('aviso')}<div><strong>${esc(a.Titulo)}</strong><p>${esc(a.Cuerpo)}</p></div><time>${fecha(a.CreadoEn)}</time></li>`).join('')}</ul>` : vacio('Todavía no hay notificaciones.')}</section>`;

const cabecera = (cara, nombre, detalle) =>
  `<div class="saludo"><span class="cara" aria-hidden="true">${cara}</span><div><h1>${esc(nombre)}</h1><p>${esc(detalle)}</p></div></div>
   <button class="suave" data-salir>Cerrar sesión</button>`;

function plazo(f) {
  const hoy = new Date().setHours(0, 0, 0, 0), dias = Math.round((new Date(f) - hoy) / 864e5);
  return dias < 0 ? `cerró el ${fecha(f)}` : dias === 0 ? 'cierra hoy' : `cierra en ${plural(dias, 'día', 'días')}`;
}

/** Los mismos requisitos que revisa usp_Postular. Solo orientan: quien decide es la base. */
function requisitos(o, p) {
  const nivelPedido = o.SoloEgresados ? 'Solo egresados' : o.CicloMinimo ? `Desde el ciclo ${o.CicloMinimo}` : 'Cualquier ciclo';
  if (!p) return [[true, nivelPedido], [true, o.Carreras]];
  return [
    [o.SoloEgresados ? p.Rol === 'egresado' : p.Rol === 'egresado' || !o.CicloMinimo || p.Ciclo >= o.CicloMinimo, nivelPedido],
    [!o.Carreras || o.Carreras.split(', ').includes(p.Carrera), o.Carreras ?? 'Todas las carreras'],
    [!!p.TieneCv, p.TieneCv ? 'CV listo' : 'Falta subir el CV']
  ];
}

function tarjetaOferta(o, p, mia) {
  const req = requisitos(o, p), cumple = req.every(r => r[0]);
  const boton = !p ? 'Intentar postular' : mia ? 'Postular otra vez' : 'Postular';
  return `<li class="tarjeta">${logo(o.Empresa)}<div><h3>${esc(o.Titulo)}</h3>
      <p>${esc(o.Empresa)} · ${esc(TIPO[o.Tipo])} · ${esc(o.Modalidad)}${o.Pago ? ' · ' + esc(o.Pago) : ''}</p>
      <ul class="checks">${p ? req.map(r => check(...r)).join('') : req.map(r => `<li>${esc(r[1])}</li>`).join('')}</ul></div>
    <div class="lado">${mia ? estado(mia.Estado) : `<p>${plural(o.Vacantes, 'vacante', 'vacantes')}, ${plazo(o.FechaLimite)}</p>`}
      <button class="${p && cumple && !mia ? '' : 'suave'}" data-hacer="postular" data-id="${o.OfertaId}">${boton}</button></div></li>`;
}

function recorrido(p, historial) {
  const pasos = historial.filter(h => h.PostulacionId === p.PostulacionId);
  const pendientes = ABIERTOS.includes(p.Estado) ? ['postulado', 'revision', 'entrevista', 'aceptado'].slice(['postulado', 'revision', 'entrevista'].indexOf(p.Estado) + 1) : [];
  const total = pasos.length;
  return `<ol class="recorrido">${pasos.map((h, i) => `<li class="hecho ${i < total - 1 ? 'sigue' : ''} ${['rechazado', 'retirado'].includes(h.EstadoNuevo) ? 'fin-mal' : ''}">${esc(ESTADO[h.EstadoNuevo])}<small>${fecha(h.FechaHora)}</small></li>`).join('')}${
    pendientes.map(e => `<li>${e === 'aceptado' ? 'Resultado' : esc(ESTADO[e])}</li>`).join('')}</ol>`;
}

/* ---------- Pantallas: devuelven la banda y el contenido ---------- */
const VISTAS = {
  async estudiante() {
    const d = await pedir('estudiante');
    const mia = o => d.postulaciones.find(p => p.OfertaId === o.OfertaId);
    const paraMi = d.ofertas.filter(o => requisitos(o, yo).every(r => r[0]));
    const lista = vista.ofertas === 'mias' ? paraMi : d.ofertas;
    return [
      cabecera(esc(iniciales(yo.Nombre)), `Hola, ${yo.Nombre.split(' ')[0]}`, `${yo.Carrera}, ${nivel(yo)}`),
      `<section>${titulo('Ofertas abiertas', 'Los requisitos te orientan, pero quien decide es la base de datos.',
          segmento('ofertas', vista.ofertas, [['todas', `Todas (${d.ofertas.length})`], ['mias', `Cumplo (${paraMi.length})`]]))}
        ${lista.length ? `<ul class="tarjetas">${lista.map(o => tarjetaOferta(o, yo, mia(o))).join('')}</ul>`
          : vacio(d.ofertas.length ? 'Ninguna oferta abierta coincide con tu perfil. Mira «Todas».' : 'No hay ofertas abiertas. Para volver a los datos iniciales, cierra la sesión y pulsa «Restaurar datos».')}</section>
      <section>${titulo('Mis postulaciones')}${d.postulaciones.length ? `<ul class="tarjetas">${d.postulaciones.map(p => `
        <li class="tarjeta" data-fila="p${p.PostulacionId}">${logo(p.Empresa)}<div><h3>${esc(p.Titulo)}</h3><p>${esc(p.Empresa)}</p></div>
          <div class="lado">${ABIERTOS.includes(p.Estado) ? `<button class="suave" data-hacer="retirar" data-id="${p.PostulacionId}">Retirar</button>` : estado(p.Estado)}</div>
          ${recorrido(p, d.historial)}</li>`).join('')}</ul>` : vacio('Aún no has postulado. Elige una oferta de arriba.')}</section>` + avisos(d.avisos)
    ];
  },

  async docente() {
    const d = await pedir('docente');
    return [
      cabecera(esc(iniciales(yo.Nombre)), `Hola, ${yo.Nombre.split(' ')[0]}`, 'Docente: consulta ofertas y el directorio'),
      `<section>${titulo('Ofertas abiertas', 'Un docente puede verlas, pero no postular. Inténtalo y mira qué responde la base.')}
        ${d.ofertas.length ? `<ul class="tarjetas">${d.ofertas.map(o => tarjetaOferta(o)).join('')}</ul>` : vacio('No hay ofertas abiertas.')}</section>
      <section>${titulo('Directorio', 'Sale de una vista que no incluye teléfono, CV ni contraseña.', buscador('Buscar por nombre o carrera'))}
        ${tabla(['Nombre', 'Carrera', 'Ciclo', 'Correo'], d.directorio.map(u => [esc(u.Nombre), esc(u.Carrera), u.Ciclo ?? 'Egresado', esc(u.Correo)]))}</section>`
    ];
  },

  async empresa() {
    const d = await pedir('empresa'), e = d.empresa ?? {};
    const banda = cabecera(esc(iniciales(e.Empresa ?? 'E')), e.Empresa ?? 'Empresa',
      `${yo.Nombre}. ${ESTADO[e.Estado] ?? 'Sin empresa'}, ${plural(e.PracticantesHistoricos ?? 0, 'persona aceptada', 'personas aceptadas')} hasta hoy`);
    const o = d.ofertas.find(x => x.OfertaId === vista.oferta) ?? d.ofertas[0];
    if (!o) return [banda, `<section>${titulo('Postulantes')}${vacio('Esta empresa todavía no tiene ofertas.')}</section>` + avisos(d.avisos)];

    vista.oferta = o.OfertaId; // al cerrarse una oferta cambia el orden: no saltar a otra
    const de = est => d.postulantes.filter(p => p.OfertaId === o.OfertaId && p.Estado === est);
    const SIGUIENTE = { postulado: 'revision', revision: 'entrevista', entrevista: 'aceptado' };
    const MOVER = { revision: 'Pasar a revisión', entrevista: 'Citar a entrevista', aceptado: 'Aceptar', rechazado: 'Rechazar' };
    const ficha = p => `<div class="ficha" draggable="true" data-fila="p${p.PostulacionId}" data-id="${p.PostulacionId}">
      <div><strong>${esc(p.Postulante)}</strong><p>${esc(p.Carrera)}, ${nivel(p)}</p></div>
      <select data-mover="${p.PostulacionId}" aria-label="Mover a ${esc(p.Postulante)}"><option value="">Mover…</option>${
        Object.entries(MOVER).filter(([v]) => v !== p.Estado).map(([v, t]) => `<option value="${v}">${t}${v === SIGUIENTE[p.Estado] ? ' (siguiente)' : ''}</option>`).join('')}</select></div>`;
    const columna = est => `<div class="columna" data-soltar="${est === 'postulado' ? '' : est}"><h3>${ESTADO[est]}<span>${de(est).length}</span></h3>${de(est).map(ficha).join('')}</div>`;
    const destino = est => `<div class="destino ${est}" data-soltar="${est}"><h3>${est === 'aceptado' ? 'Aceptados' : 'Rechazados'}<span>${est === 'aceptado' ? `${de(est).length} de ${o.Vacantes}` : de(est).length}</span></h3>
      ${de(est).map(p => `<div class="ficha lista-fin" data-fila="p${p.PostulacionId}">${esc(p.Postulante)}</div>`).join('')}</div>`;
    const enProceso = x => d.postulantes.filter(p => p.OfertaId === x.OfertaId && ABIERTOS.includes(p.Estado)).length;
    return [banda, `<section>${titulo('Postulantes', 'Arrastra a una persona a otra etapa o usa «Mover…». La base comprueba las reglas.')}
      <div class="ofertas">${d.ofertas.map(x => `<button data-hacer="oferta" data-id="${x.OfertaId}" aria-pressed="${x === o}">${esc(x.Titulo)}
        <small>${x.Activa ? `${enProceso(x)} en proceso, ${plazo(x.FechaLimite)}` : 'Convocatoria cerrada'}</small></button>`).join('')}</div>
      <div class="tablero">${ABIERTOS.map(columna).join('')}<div class="resultado">${destino('aceptado')}${destino('rechazado')}</div></div>
      </section>` + avisos(d.avisos)];
  },

  async admin() {
    const d = await pedir('admin');
    const ficha = e => `<li class="tarjeta" data-fila="e${e.EmpresaId}">${logo(e.NombreCorto)}<div><h3>${esc(e.NombreCorto)}</h3>
        <p>${esc(e.Sector)}. Representante: ${esc(e.RepNombre)}</p>
        <ul class="checks">${check(e.RucValido, `RUC ${e.Ruc} ${e.RucValido ? 'válido' : 'no válido'}`)}<li>${plural(e.OfertasActivas, 'oferta activa', 'ofertas activas')}</li></ul>
        ${e.NotaRevision ? `<p>Nota: ${esc(e.NotaRevision)}</p>` : ''}</div>
      <div class="lado">${estado(e.Estado)}<div class="botones">
        ${e.Estado !== 'verificada' ? `<button data-hacer="verificar" data-estado="verificada" data-id="${e.EmpresaId}">Verificar</button>` : ''}
        ${e.Estado !== 'rechazada' ? `<button class="peligro" data-hacer="verificar" data-estado="rechazada" data-id="${e.EmpresaId}">Rechazar</button>` : ''}</div></div></li>`;
    const grupo = (t, ayuda, filas, nada) => `<section>${titulo(t, ayuda)}${filas.length ? `<ul class="tarjetas">${filas.map(ficha).join('')}</ul>` : vacio(nada)}</section>`;
    const pendientes = d.filter(e => e.Estado === 'pendiente'), resto = d.filter(e => e.Estado !== 'pendiente');
    return [
      cabecera(icono('admin'), 'Oficina de Empleabilidad', 'Administrador: decide qué empresas pueden publicar'),
      grupo(`Por revisar (${pendientes.length})`, 'Solo las empresas verificadas muestran sus ofertas a los estudiantes.', pendientes, 'No queda ninguna empresa por revisar.') +
      grupo(`Ya revisadas (${resto.length})`, 'Si rechazas una, sus ofertas activas se cierran en la misma operación.', resto, 'Todavía no se revisó ninguna.')
    ];
  },

  async auditor() {
    const d = await pedir('auditoria'), ultimo = d.postulaciones[0]?.HistorialId ?? 0;
    const cambio = h => `${h.EstadoAnterior ? estado(h.EstadoAnterior) + ' → ' : ''}${estado(h.EstadoNuevo)}`;
    const quien = x => x.UsuarioAppId ? 'N.º ' + x.UsuarioAppId : 'Sin usuario';
    const REGISTROS = {
      postulaciones: () => tabla(['Cuándo', 'Postulación', 'Cambio', 'Nota', 'Usuario'], d.postulaciones.map(h => [hora(h.FechaHora), `N.º ${h.PostulacionId}, ${esc(h.Titulo)}`, cambio(h), esc(h.Nota), quien(h)])),
      errores: () => tabla(['Cuándo', 'Regla que se rompió', 'Error', 'Procedimiento', 'Usuario'], d.errores.map(x => [hora(x.FechaHora), esc(x.Mensaje), x.NumeroError, `<code>${esc(x.Procedimiento)}</code>`, quien(x)])),
      empresas: () => tabla(['Cuándo', 'Empresa', 'Cambio', 'Nota', 'Usuario'], d.empresas.map(h => [hora(h.FechaHora), esc(h.Empresa), cambio(h), esc(h.Nota), quien(h)]))
    };
    return [
      cabecera(icono('auditor'), 'Auditoría', `${yo.Nombre}, auditor: solo puede leer lo que pasó`),
      `<section class="caja">${titulo('¿Se puede borrar el historial?', 'Hay dos barreras: al auditor lo frena su permiso; al dueño de la base, un trigger INSTEAD OF.')}
        <div class="botones"><button class="peligro" data-hacer="alterar" data-rol="auditor" data-id="${ultimo}">Borrar como auditor</button>
        <button class="peligro" data-hacer="alterar" data-rol="dueno" data-id="${ultimo}">Borrar como dueño de la base</button></div></section>
      <section>${titulo('Registros', 'Los 40 más recientes de cada tipo. Los escriben los triggers y los procedimientos, no esta página.', buscador('Buscar en los registros'))}
        <div class="botones" style="margin-bottom:12px">${segmento('registro', vista.registro, [['postulaciones', 'Postulaciones'], ['errores', `Intentos fallidos (${d.errores.length})`], ['empresas', 'Empresas']])}</div>
        ${REGISTROS[vista.registro]()}</section>`
    ];
  },

  async reportes() {
    const d = await pedir('reportes');
    const suma = c => d.carreras.reduce((n, f) => n + f[c], 0), total = suma('Postularon'), aceptados = suma('Aceptados');
    const barras = (filas, nombre, valor, texto, ayuda) => {
      const max = Math.max(...filas.map(valor), 1);
      return `<div class="barras">${filas.map(f => `<span>${nombre(f)}</span><div title="${esc(ayuda(f))}"><i style="width:${valor(f) / max * 54}%"></i><b>${texto(f)}</b></div>`).join('')}</div>`;
    };
    const paso = f => f.Cambio.split(' → ').map(e => ESTADO[e] ?? e).join(' → ');
    const maxMes = Math.max(...d.meses.map(m => m.Postulaciones), 1), maxCarrera = Math.max(...d.carreras.map(c => c.Postularon), 1);
    const ETAPAS = [['Postularon', 'Postularon'], ['Revision', 'Revisión'], ['Entrevista', 'Entrevista'], ['Aceptados', 'Aceptados']];
    return [
      cabecera(icono('reportes'), 'Reportes', 'Consultas con CTE y funciones de ventana, calculadas ahora'),
      `<div class="cifras">
        <div class="caja"><strong>${total}</strong><span>postulaciones</span></div><div class="caja"><strong>${suma('Entrevista')}</strong><span>llegaron a entrevista</span></div>
        <div class="caja"><strong>${aceptados}</strong><span>fueron aceptadas</span></div><div class="caja"><strong>${total ? (100 * aceptados / total).toFixed(1) : 0} %</strong><span>tasa de aceptación</span></div></div>
      <div class="reportes">
        <section class="caja"><h2>Empresas con más postulaciones</h2><p><code>RANK()</code> y porcentaje con <code>SUM() OVER ()</code></p>
          ${barras(d.empresas, f => `${f.Puesto}.º ${esc(f.Empresa)}`, f => f.Postulaciones, f => `${f.Postulaciones} (${f.Pct ?? 0} %)`, f => `${f.Empresa}: ${f.Postulaciones} postulaciones`)}</section>
        <section class="caja"><h2>Días promedio entre etapas</h2><p><code>LAG()</code> compara cada paso con el anterior</p>
          ${barras(d.tiempos, f => esc(paso(f)), f => f.Dias, f => f.Dias, f => `Promedio de ${f.Casos} casos`)}</section>
        <section class="caja todo"><h2>Postulaciones por mes</h2><p>Acumulado con <code>SUM() OVER (ORDER BY mes)</code></p>
          <div class="columnas">${d.meses.map(m => `<div title="${m.Postulaciones} en el mes, ${m.Acumulado} acumuladas"><b>${m.Postulaciones}</b><i style="height:${m.Postulaciones / maxMes * 84}%"></i></div>`).join('')}</div>
          <div class="ejes">${d.meses.map(m => `<span>${new Date(m.Mes).toLocaleDateString('es-PE', { month: 'short', year: '2-digit' })}<br>Van ${m.Acumulado}</span>`).join('')}</div></section>
        <section class="caja todo"><h2>Hasta dónde llega cada carrera</h2><p>Dos CTE seguidas y <code>DENSE_RANK()</code> por tasa de aceptación</p>
          <div class="leyenda">${ETAPAS.map((e, i) => `<span><i class="e${i}"></i>${e[1]}</span>`).join('')}</div>
          <div class="desliza"><table><thead><tr><th>Puesto</th><th>Carrera</th><th>Recorrido</th>${ETAPAS.map(e => `<th class="n">${e[1]}</th>`).join('')}<th class="n">Tasa</th></tr></thead>
          <tbody>${d.carreras.map(c => `<tr><td>${c.Puesto}.º</td><td>${esc(c.Carrera)}</td><td><div class="embudo" title="${ETAPAS.map(e => `${e[1]}: ${c[e[0]]}`).join(', ')}">${
            ETAPAS.map((e, i) => `<i class="e${i}" style="width:${c[e[0]] / maxCarrera * 100}%"></i>`).join('')}</div></td>${ETAPAS.map(e => `<td class="n">${c[e[0]]}</td>`).join('')}<td class="n">${(100 * c.Aceptados / c.Postularon).toFixed(1)} %</td></tr>`).join('')}</tbody></table></div></section></div>`
    ];
  },

  async permisos() {
    const d = await pedir('permisos', {});
    const [f, c] = (vista.celda ?? '5-3').split('-').map(Number), sel = d[f].celdas[c], rol = r => ROL[r];
    return [
      cabecera(icono('permisos'), 'Permisos por rol', 'Cada celda acaba de probarse en SQL Server con ese rol'),
      `<section>${titulo('Qué puede hacer cada rol', 'Pulsa una celda para ver qué respondió la base.', '<button class="suave" data-hacer="repetir">Probar otra vez</button>')}
        <div class="caja desliza"><table class="matriz"><thead><tr><th>Intento</th>${d[0].celdas.map(x => `<th>${rol(x.rol)}</th>`).join('')}</tr></thead>
        <tbody>${d.map((x, i) => `<tr><td><b>${esc(x.texto)}</b></td>${x.celdas.map((y, j) =>
          `<td><button class="celda ${y.permitido ? '' : 'no'}" data-hacer="celda" data-valor="${i}-${j}" aria-pressed="${i === f && j === c}">${icono(y.permitido ? 'si' : 'no')}${y.permitido ? 'Puede' : 'No puede'}</button></td>`).join('')}</tr>`).join('')}</tbody></table></div></section>
      <section class="caja">${titulo(`${rol(sel.rol)}: ${d[f].texto.toLowerCase()}`, sel.permitido ? 'La base permitió la consulta.' : esc(enEspanol(sel.mensaje)))}
        <code>${esc(d[f].sql)}</code>${sel.permitido ? '' : `<p class="nota" style="margin-top:8px">Error ${sel.error}: ${esc(sel.mensaje)}</p>`}</section>`
    ];
  }
};

/* ---------- Panel: lo que pasó en la base ---------- */
const VEREDICTO = {
  commit: ['COMMIT', 'Todo salió bien y quedó guardado.'],
  rollback: ['ROLLBACK', 'Algo falló: no se guardó ningún cambio de la operación.'],
  denegado: ['PERMISO DENEGADO', 'La operación ni siquiera empezó.']
};
const ACCION = { EXECUTE: 'ejecutar', SELECT: 'leer', DELETE: 'borrar en', UPDATE: 'modificar', INSERT: 'escribir en' };

/** Traduce los mensajes de permiso de SQL Server; los de las reglas ya están en español. */
function enEspanol(m) {
  const r = /The (\w+) permission was denied on the (?:object|column) '([^']+)'/.exec(m ?? '');
  return r ? `Este rol no tiene permiso para ${ACCION[r[1]] ?? r[1]} ${r[2]}.` : m;
}

const VIAS = {
  commit: [['si', 'Permiso'], ['si', 'Reglas'], ['si', 'Cambios'], ['si', 'COMMIT']],
  rollback: [['si', 'Permiso'], ['no', 'Reglas'], ['nada', 'Cambios'], ['nada', 'COMMIT']],
  denegado: [['no', 'Permiso'], ['nada', 'Reglas'], ['nada', 'Cambios'], ['nada', 'COMMIT']]
};

function mostrarOperacion(i, nueva) {
  const { o } = operaciones[i], [nombre, sentido] = VEREDICTO[o.resultado], claro = enEspanol(o.mensaje);
  $('#operacion').innerHTML = `<div class="${nueva ? 'nueva' : ''}">
    <div class="veredicto ${o.resultado}"><strong>${nombre}</strong>${sentido}</div>
    <ol class="via">${VIAS[o.resultado].map(([e, t], k) => `<li style="--k:${k}" class="${{ si: 'bien', no: 'mal', nada: '' }[e]}"><b>${icono(e)}</b>${t}</li>`).join('')}</ol>
    ${o.error ? `<h3>Por qué se detuvo</h3><p>${esc(claro)}</p><p class="original">Error ${o.error}${claro === o.mensaje ? '' : ': ' + esc(o.mensaje)}</p>` : ''}
    ${o.filas.length ? `<h3>${o.resultado === 'commit' ? plural(o.filas.length, 'fila nueva', 'filas nuevas') : 'Solo quedó anotado el intento'}</h3><ul class="filas">${o.filas.map(f => `<li><code>${esc(f.Tabla)}</code>${esc(f.Detalle)}</li>`).join('')}</ul>` : ''}
    <h3>Se ejecutó como <code>${esc(o.usuario)}</code></h3><pre>${esc(o.sql)}</pre></div>`;
  $('#anteriores').innerHTML = operaciones.length > 1 ? `<h3>Operaciones recientes</h3>${operaciones.map((a, k) =>
    `<button data-operacion="${k}" ${k === i ? 'aria-current="true"' : ''}><span>${esc(a.nombre)}</span><span class="r-${a.o.resultado}">${VEREDICTO[a.o.resultado][0].split(' ').pop()}</span></button>`).join('')}` : '';
  if (nueva) {
    $('#panel').scrollTop = 0;
    const a = $('#aviso');
    a.hidden = false;
    a.innerHTML = `<span class="r-${o.resultado}">${nombre}</span><span>Ver detalle</span>`;
  }
}

function panelInicial() {
  operaciones = [];
  $('#anteriores').innerHTML = '';
  $('#aviso').hidden = true;
  const rol = yo?.Rol === 'egresado' ? 'estudiante' : yo?.Rol;
  $('#operacion').innerHTML = `<p>Entraste como ${esc(ROL[yo?.Rol]?.toLowerCase())}. Para la base eres <code>demo_${esc(rol)}</code>, con los permisos de <code>rol_${esc(rol)}</code>.</p>
    <h3>Al hacer una operación verás</h3>
    <ul class="guia"><li>COMMIT: se guardó todo.</li><li>ROLLBACK: se rompió una regla y no se guardó nada.</li><li>Permiso denegado: el rol no puede hacerlo.</li></ul>`;
}

/* ---------- Servidor ---------- */
async function pedir(ruta, cuerpo) {
  const r = await fetch('/api/' + ruta, cuerpo === undefined ? {} :
    { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(cuerpo) });
  const datos = await r.json().catch(() => null);
  if (!r.ok) {
    const e = new Error(datos?.error ?? `El servidor respondió ${r.status}`);
    e.sinSesion = r.status === 401;
    throw e;
  }
  return datos;
}

async function operar(ruta, cuerpo, nombre, marca) {
  $$('#vista button, #vista select, [data-salir]').forEach(b => { b.disabled = true; });
  $('#progreso').hidden = false;
  try {
    const o = await pedir(ruta, cuerpo);
    operaciones = [{ o, nombre }, ...operaciones].slice(0, 6);
    mostrarOperacion(0, true);
    await dibujar();
    $$('[data-salir]').forEach(b => { b.disabled = false; });
    if (marca) $(`[data-fila="${marca}"]`)?.classList.add(o.resultado === 'commit' ? 'cambio' : 'rebote');
  } catch (e) { fallo(e); }
  $('#progreso').hidden = true;
}

/** Abre un diálogo y devuelve true si se aceptó. */
function dialogo(id) {
  const d = $(id);
  d.returnValue = 'no';
  d.showModal();
  return new Promise(listo => d.addEventListener('close', () => listo(d.returnValue === 'si'), { once: true }));
}

async function pedirMotivo(t) {
  const texto = $('#motivo-texto');
  $('#motivo-titulo').textContent = t;
  texto.value = '';
  const espera = dialogo('#motivo');
  texto.focus();
  return await espera ? texto.value : null;
}

async function mover(id, est) {
  const nombre = $(`[data-fila="p${id}"] strong`)?.textContent ?? 'postulante';
  const nota = est === 'rechazado' ? await pedirMotivo(`Rechazar a ${nombre}`) : '';
  if (nota !== null) await operar('cambiar-estado', { objetivoId: id, estado: est, nota }, `Pasar a «${ESTADO[est]}»`, 'p' + id);
}

/* ---------- Dibujar ---------- */
function fallo(e) {
  if (e.sinSesion) return mostrarEntrada(e.message);
  $('#vista').innerHTML = `<section class="caja">${titulo('No se pudo leer la base', esc(e.message))}
    <p style="margin-bottom:16px">Comprueba que el servicio de SQL Server esté iniciado. Si la base no existe o le faltan procedimientos, cierra la sesión y pulsa «Restaurar datos».</p>
    <button data-hacer="reintentar">Reintentar</button></section>`;
}

async function dibujar(entrada) {
  const mio = ++turno;
  $('#navegacion').innerHTML = VE[yo.Rol].map(id => `<a href="#${id}" ${id === pantalla ? 'aria-current="page"' : ''}>${icono(id)}${PANTALLAS[id]}</a>`).join('');
  document.title = `${PANTALLAS[pantalla]} | TalentoMDD`;
  if (entrada) $('#progreso').hidden = false;
  try {
    const [banda, html] = await VISTAS[pantalla]();
    if (mio !== turno) return;
    $('#cabecera').innerHTML = banda;
    $('#vista').innerHTML = html;
    if (entrada) { $('#vista').classList.remove('aparece'); void $('#vista').offsetWidth; $('#vista').classList.add('aparece'); }
  } catch (e) { if (mio === turno) fallo(e); }
  if (entrada && mio === turno) $('#progreso').hidden = true;
}

/* ---------- Entrar y salir ---------- */
function mostrarEntrada(mensaje, bien) {
  yo = null;
  turno++;
  document.body.className = 'fuera';
  document.title = 'Entrar | TalentoMDD';
  $('#entrada').hidden = false;
  $('#progreso').hidden = true;
  // No queda en la página nada de la persona anterior
  ['#navegacion', '#cabecera', '#vista', '#operacion', '#anteriores'].forEach(s => { $(s).innerHTML = ''; });
  $('#aviso').hidden = true;
  operaciones = [];
  $('#clave').value = '';
  const e = $('#error');
  e.hidden = !mensaje;
  e.className = bien ? 'bien' : '';
  e.textContent = mensaje ?? '';
}

async function mostrarApp(cuenta) {
  yo = cuenta;
  Object.assign(vista, { ofertas: 'todas', registro: 'postulaciones', oferta: 0, celda: null });
  document.body.className = '';
  $('#entrada').hidden = true;
  $('#clave').value = '';
  pantalla = leerRuta();
  history.replaceState(null, '', '#' + pantalla);
  scrollTo(0, 0);
  panelInicial();
  await dibujar(true);
}

async function entrar(correo, clave) {
  const botones = $$('#entrada button');
  botones.forEach(b => { b.disabled = true; });
  $('#progreso').hidden = false;
  try { await mostrarApp(await pedir('entrar', { correo, clave })); }
  catch (e) { mostrarEntrada(e.message); $('#clave').focus(); }
  $('#progreso').hidden = true;
  botones.forEach(b => { b.disabled = false; });
}

async function salir() {
  try { await pedir('salir', {}); } catch (e) { return fallo(e); }
  history.replaceState(null, '', location.pathname); // la siguiente persona empieza en su pantalla principal
  mostrarEntrada();
  $('#correo').focus();
}

async function iniciar() {
  const c = $('#conexion');
  try {
    const s = await pedir('estado');
    if (!s.datos.Lista) throw new Error('A la base le falta el inicio de sesión. Pulsa «Restaurar datos» para crearla de nuevo.');
    c.textContent = $('.base').textContent = `Conectada a ${s.baseDatos}`;
    c.className = 'si';
    const { cuenta } = await pedir('sesion');
    if (cuenta) await mostrarApp(cuenta); else mostrarEntrada();
  } catch (e) {
    c.textContent = 'Sin conexión con la base';
    c.className = 'no';
    mostrarEntrada(e.message);
  }
}

async function mostrarCuentas() {
  const cuentas = await pedir('cuentas').catch(() => []);
  const ICONO = { Egresado: 'estudiante', Administrador: 'admin' };
  $('#pruebas').hidden = !cuentas.length;
  $('#cuentas').innerHTML = cuentas.map((x, i) =>
    `<button type="button" data-cuenta="${i}">${icono(ICONO[x.rol] ?? x.rol.toLowerCase())}<span>${esc(x.rol)}</span><small>${esc(x.nombre)}</small><small>${esc(x.detalle)}</small></button>`).join('');
  $('#cuentas').onclick = e => {
    const x = cuentas[e.target.closest('[data-cuenta]')?.dataset.cuenta];
    if (x) { $('#correo').value = x.correo; entrar(x.correo, x.clave); }
  };
}

/* ---------- Eventos ---------- */
function leerRuta() {
  const id = location.hash.slice(1);
  return VE[yo.Rol].includes(id) ? id : VE[yo.Rol][0];
}
addEventListener('hashchange', () => { if (!yo) return; pantalla = leerRuta(); scrollTo(0, 0); dibujar(true); });

// Si en otra pestaña entró otra persona, esta se actualiza
addEventListener('focus', async () => {
  if (!yo) return;
  const s = await pedir('sesion').catch(() => null);
  if (s && yo && s.cuenta?.UsuarioId !== yo.UsuarioId) iniciar();
});

$('#formulario').addEventListener('submit', e => { e.preventDefault(); entrar($('#correo').value, $('#clave').value); });
$('#cabecera').addEventListener('click', e => { if (e.target.closest('[data-salir]')) salir(); });
$('[data-salto]').addEventListener('click', e => { e.preventDefault(); $('#vista').focus(); });
$('#aviso').addEventListener('click', () => { $('#panel').scrollIntoView({ block: 'start' }); $('#aviso').hidden = true; });
$('#panel').addEventListener('click', e => {
  const b = e.target.closest('[data-operacion]');
  if (b) { mostrarOperacion(Number(b.dataset.operacion)); $('#panel').scrollTop = 0; }
});

document.addEventListener('change', e => {
  if (e.target.dataset.mover && e.target.value) {
    const est = e.target.value;
    e.target.value = '';
    mover(Number(e.target.dataset.mover), est);
  }
});

document.addEventListener('input', e => {
  if (e.target.id !== 'buscar') return;
  const t = sinTildes(e.target.value.trim());
  $$('#vista [data-buscable]').forEach(f => { f.hidden = !sinTildes(f.textContent).includes(t); });
});

$('#vista').addEventListener('click', async e => {
  const b = e.target.closest('[data-hacer]');
  if (!b) return;
  const id = Number(b.dataset.id), est = b.dataset.estado;
  switch (b.dataset.hacer) {
    case 'postular': return operar('postular', { objetivoId: id }, 'Postular');
    case 'retirar': return operar('retirar', { objetivoId: id }, 'Retirar postulación', 'p' + id);
    case 'verificar': {
      const nota = est === 'rechazada' ? await pedirMotivo('Rechazar empresa') : '';
      if (nota !== null) operar('verificar', { objetivoId: id, estado: est, nota }, est === 'verificada' ? 'Verificar empresa' : 'Rechazar empresa', 'e' + id);
      return;
    }
    case 'alterar': return operar('alterar-auditoria', { objetivoId: id, rol: b.dataset.rol }, 'Borrar historial');
    case 'elegir': vista[b.dataset.grupo] = b.dataset.valor; return dibujar();
    case 'oferta': vista.oferta = id; return dibujar();
    case 'celda': vista.celda = b.dataset.valor; return dibujar();
    case 'repetir': return dibujar(true);
    case 'reintentar': return iniciar();
  }
});

/* Arrastrar postulantes entre etapas */
let arrastrada = null;
const zonaDe = e => arrastrada && e.target.closest('[data-soltar]');
$('#vista').addEventListener('dragstart', e => {
  const f = e.target.closest('.ficha[draggable]');
  if (!f) return;
  arrastrada = f;
  e.dataTransfer.effectAllowed = 'move';
  e.dataTransfer.setData('text/plain', f.dataset.id);
  $('.tablero').classList.add('arrastrando');
});
$('#vista').addEventListener('dragover', e => {
  const z = zonaDe(e);
  $$('.encima').forEach(x => { if (x !== z) x.classList.remove('encima'); });
  if (z?.dataset.soltar && !z.contains(arrastrada)) { e.preventDefault(); z.classList.add('encima'); }
});
$('#vista').addEventListener('drop', e => {
  const z = zonaDe(e);
  if (!z?.dataset.soltar) return;
  e.preventDefault();
  mover(Number(arrastrada.dataset.id), z.dataset.soltar);
});
document.addEventListener('dragend', () => {
  arrastrada = null;
  $('.tablero')?.classList.remove('arrastrando');
  $$('.encima').forEach(x => x.classList.remove('encima'));
});

$('#restaurar').addEventListener('click', async e => {
  if (!await dialogo('#confirmar')) return;
  const b = e.target;
  b.disabled = true;
  b.textContent = 'Restaurando…';
  $('#progreso').hidden = false;
  try {
    await pedir('restaurar', {});
    await iniciar();
    mostrarEntrada('Datos restaurados. Ya puedes entrar.', true);
  } catch (x) { mostrarEntrada(x.message); }
  $('#progreso').hidden = true;
  b.disabled = false;
  b.textContent = 'Restaurar datos';
});

mostrarCuentas();
iniciar();
