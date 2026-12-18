// FICHA DEL ROBOT: la ventana que se abre al tocar una carta (en el Album y en Mis figuras).
// Muestra la carta, su nivel (promedio), las 4 estadisticas, la energia, el poder especial
// y las mejoras ("Activar" con creditos o con monedas). Se adapta al celular (hoja desde abajo).
import { supabase } from './supabase.js'
import { estado, rutaCarta, pintarSaldo, cargarRobot } from './estado.js'
import { aviso, el, conIcono } from './ui.js'

const $ = (id) => document.getElementById(id)

const RAREZAS = { comun: 'Común', superbot: 'SuperBot', premium: 'Premium', evento: 'Evento', campeon: 'Campeón' }

const STATS = [
  { k: 'salud',     nombre: 'Salud',     icono: '❤️' },
  { k: 'dano',      nombre: 'Daño',      icono: '⚔️' },
  { k: 'velocidad', nombre: 'Velocidad', icono: '💨' },
  { k: 'agilidad',  nombre: 'Agilidad',  icono: '🌀' }
]

// tipo de ataque del poder especial: [emoji, nombre]
const PODERES = {
  fuego: ['🔥', 'Fuego'], hielo: ['❄️', 'Hielo'], rayo: ['🌩️', 'Rayo'], sismico: ['🌋', 'Sísmico'],
  laser: ['🎯', 'Láser'], veneno: ['☠️', 'Veneno'], sombra: ['👻', 'Sombra'], magnetico: ['🧲', 'Magnético'],
  plasma: ['🟣', 'Plasma'], metal: ['🔩', 'Metal']
}

// Cada mejora usa un tipo de moneda y toca 2 estadisticas
const MEJORAS = {
  creditos: { titulo: 'Con créditos', a: ['salud', 'Salud'],         b: ['dano', 'Daño'],          costo: 'costo_creditos' },
  monedas:  { titulo: 'Con monedas',  a: ['velocidad', 'Velocidad'], b: ['agilidad', 'Agilidad'],  costo: 'costo_monedas' }
}

// Color segun el promedio: 50-59 rojo, 60-69 anaranjado, 70-79 amarillo, 80-89 verde, 90-99 celeste, 100 dorado
export function claseNivel(n) {
  if (n >= 100) return 'nv-dorado'
  if (n >= 90) return 'nv-celeste'
  if (n >= 80) return 'nv-verde'
  if (n >= 70) return 'nv-amarillo'
  if (n >= 60) return 'nv-naranja'
  return 'nv-rojo'
}

let actual = null   // { carta, inv, acciones, sel, ocupado, cargando, subieron }

export function abrirFicha(carta, inv, acciones = {}) {
  const sesion = {
    carta, inv, acciones,
    sel: { creditos: 'a', monedas: 'a' },   // opcion elegida en cada mejora
    ocupado: false,
    cargando: !estado.robots.has(carta.id),
    subieron: null                           // estadisticas que acaban de subir (para animarlas)
  }
  actual = sesion
  $('modal').hidden = false
  document.body.classList.add('sin-scroll')
  pintar()
  // trae los datos frescos del robot (por si cambiaron) y vuelve a dibujar
  cargarRobot(carta.id).then(() => {
    sesion.cargando = false
    if (actual === sesion) pintar()
  })
}

export function cerrarFicha() {
  actual = null
  $('modal').hidden = true
  document.body.classList.remove('sin-scroll')
}

$('modal')?.addEventListener('click', (e) => { if (e.target.id === 'modal') cerrarFicha() })
document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && actual) cerrarFicha() })

// ---------- dibujo ----------
function pintar() {
  if (!actual) return
  const { carta, inv, acciones } = actual
  const r = estado.robots.get(carta.id)
  const caja = $('ficha')
  const y = caja.querySelector('.ficha-scroll')?.scrollTop ?? 0

  caja.className = `modal-caja ficha${r?.maximo ? ' maximo' : ''}`
  caja.dataset.rareza = carta.rareza

  // cabecera fija
  const cab = el('div', 'ficha-cab')
  const tit = el('div', 'ficha-tit')
  const copias = inv ? ` · Tienes ${inv.cantidad}${inv.pegada ? '' : ' · Sin pegar'}` : ''
  tit.append(el('strong', '', carta.nombre), el('small', '', `#${carta.id} · ${RAREZAS[carta.rareza]}${copias}`))
  const x = el('button', 'ficha-x secundario', '✕')
  x.type = 'button'; x.setAttribute('aria-label', 'Cerrar'); x.onclick = cerrarFicha
  cab.append(tit, x)

  // cuerpo con scroll
  const cuerpo = el('div', 'ficha-scroll')
  cuerpo.appendChild(bloqueArriba(carta, r))
  if (r) {
    cuerpo.append(bloqueStats(r), bloqueEnergia(r), bloquePoder(r), bloqueMejoras(r))
  } else {
    cuerpo.appendChild(el('p', 'ficha-nota',
      actual.cargando ? 'Cargando estadísticas…' : 'Este robot aún no tiene estadísticas (falta ejecutar el script 24 en Supabase).'))
  }

  // botones de abajo (siempre visibles)
  const pie = el('div', 'ficha-pie')
  if (acciones.pegar) { const b = el('button', '', 'Pegar en álbum'); b.type = 'button'; b.onclick = acciones.pegar; pie.appendChild(b) }
  if (acciones.ir) { const b = el('button', '', 'Ver en álbum'); b.type = 'button'; b.onclick = acciones.ir; pie.appendChild(b) }
  const cerrar = el('button', 'secundario', 'Cerrar'); cerrar.type = 'button'; cerrar.onclick = cerrarFicha
  pie.appendChild(cerrar)

  caja.replaceChildren(cab, cuerpo, pie)
  cuerpo.scrollTop = y
  actual.subieron = null
}

// carta a la izquierda; a la derecha el nivel (promedio) con su color
function bloqueArriba(carta, r) {
  const arriba = el('div', 'ficha-arriba')
  const marco = el('div', 'ficha-carta')
  marco.dataset.rareza = carta.rareza
  const img = el('img'); img.src = rutaCarta(carta.archivo); img.alt = carta.nombre
  marco.appendChild(img)
  if (r?.maximo) marco.appendChild(el('span', 'sello-max', '★ MAX'))
  arriba.appendChild(marco)
  if (!r) return arriba

  const niv = el('div', `ficha-nivel ${claseNivel(r.nivel)}`)
  const prog = Math.max(4, Math.min(100, ((r.promedio - r.nivel_min) / (r.nivel_max - r.nivel_min)) * 100))
  const num = el('div', 'nivel-num')
  num.style.setProperty('--prog', r.maximo ? 100 : prog)
  num.append(el('b', '', String(r.nivel)), el('small', '', 'MEDIA'))
  const barra = el('div', 'nivel-barra'); const rel = el('i'); rel.style.width = `${r.maximo ? 100 : prog}%`; barra.appendChild(rel)
  niv.append(
    num,
    el('strong', 'nivel-titulo', r.maximo ? '¡Nivel máximo!' : `Nivel ${r.nivel} de ${r.nivel_max}`),
    barra,
    el('small', '', r.maximo ? `Media ${r.promedio} · ya no se mejora` : `Media ${r.promedio} · faltan ${r.faltan} puntos`)
  )
  arriba.appendChild(niv)
  return arriba
}

// las 4 estadisticas, cada una con su barra y su numero
function bloqueStats(r) {
  const b = el('div', 'ficha-bloque')
  b.appendChild(el('h4', '', 'Estadísticas'))
  for (const s of STATS) {
    const val = r[s.k]
    const base = r.base[s.k]
    const mej = Math.max(0, Math.min(val - base, 100 - base))
    const fila = el('div', `stat-fila ${claseNivel(val)}`)
    if (actual.subieron?.has(s.k)) fila.classList.add('subio')
    const barra = el('div', 'stat-barra')
    const a = el('i', 'rel-base'); a.style.width = `${Math.min(100, base)}%`
    const m = el('i', 'rel-mej'); m.style.width = `${mej}%`
    barra.append(a, m)
    const num = el('b', 'stat-num', String(val))
    if (val > base) num.appendChild(el('small', '', `+${val - base}`))
    fila.append(el('span', 'stat-ico', s.icono), el('span', 'stat-nom', s.nombre), barra, num)
    b.appendChild(fila)
  }
  return b
}

// energia: 3 al inicio, +2 al llegar al nivel maximo; se recarga con creditos
function bloqueEnergia(r) {
  const b = el('div', 'ficha-bloque')
  const h = el('h4', '', '⚡ Energía')
  h.appendChild(el('span', '', `${r.energia} / ${r.energia_max}`))
  b.appendChild(h)

  const fila = el('div', 'baterias')
  for (let i = 0; i < r.energia_tope; i++) {
    const c = el('span', 'celda', i < r.energia_max ? '⚡' : '🔒')
    if (i < r.energia) c.classList.add('llena')
    else if (i >= r.energia_max) c.classList.add('bloq')
    fila.appendChild(c)
  }
  b.appendChild(fila)

  const pie = el('div', 'energia-pie')
  pie.appendChild(el('small', '', r.maximo
    ? 'Cada duelo gasta 1 energía.'
    : `Cada duelo gasta 1 energía. Al llegar al nivel máximo desbloquea +${r.energia_tope - r.energia_max}.`))
  const falta = r.energia_max - r.energia
  if (falta > 0) {
    const costo = falta * r.precio_energia
    const btn = el('button', 'chico exito'); btn.type = 'button'
    conIcono(btn, `Recargar ${costo}`, 'creditos')
    btn.disabled = actual.ocupado || estado.jugador.creditos < costo
    btn.onclick = recargar
    pie.appendChild(btn)
  }
  b.appendChild(pie)
  return b
}

// poder especial: se desbloquea al nivel maximo
function bloquePoder(r) {
  const libre = r.poder.desbloqueado
  const [emoji, tipo] = PODERES[r.poder.tipo] || ['✨', r.poder.tipo]
  const b = el('div', `ficha-bloque ficha-poder ${libre ? 'libre' : 'bloqueado'}`)
  b.appendChild(el('span', 'poder-ico', libre ? emoji : '🔒'))
  const txt = el('div', 'poder-txt')
  txt.append(
    el('small', '', 'Poder especial'),
    el('strong', '', libre ? r.poder.nombre : '???'),
    el('small', '', libre ? `Ataque de ${tipo} · se usará en los duelos` : `Se desbloquea al llegar al nivel ${r.nivel_max}`)
  )
  b.appendChild(txt)
  return b
}

// mejoras: con creditos (Salud / Daño) y con monedas (Velocidad / Agilidad)
function bloqueMejoras(r) {
  const b = el('div', 'ficha-bloque')
  b.appendChild(el('h4', '', 'Mejorar robot'))
  if (r.maximo) {
    b.appendChild(el('p', 'ficha-nota', '🏆 Este robot llegó a su nivel máximo: ya no se puede mejorar.'))
    return b
  }
  b.appendChild(el('p', 'ficha-nota', `Cada mejora da +2 puntos. Al llegar al promedio ${r.nivel_max} desbloquea su poder y +2 energías.`))
  const par = el('div', 'mejoras-par')
  par.append(panelMejora('creditos', r), panelMejora('monedas', r))
  b.appendChild(par)
  return b
}

function panelMejora(tipo, r) {
  const m = MEJORAS[tipo]
  const p = el('div', `mejora mejora-${tipo}`)
  p.append(el('strong', 'mejora-titulo', m.titulo), el('small', 'mejora-sub', `${m.a[1]} y ${m.b[1]}`))

  const ops = el('div', 'mejora-ops')
  for (const [clave, texto] of [['a', `+2 ${m.a[1]}`], ['b', `+2 ${m.b[1]}`], ['ambas', '+1 a cada una']]) {
    const o = el('button', actual.sel[tipo] === clave ? 'opcion activa' : 'opcion', texto)
    o.type = 'button'
    o.onclick = () => { actual.sel[tipo] = clave; pintar() }
    ops.appendChild(o)
  }

  // si solo faltan 1 o 2 puntos para el maximo, el precio baja en proporcion (igual que en el servidor)
  const puntos = Math.min(2, r.faltan)
  const costo = Math.ceil((r[m.costo] * puntos) / 2)
  const saldo = estado.jugador[tipo]
  const btn = el('button', 'exito activar'); btn.type = 'button'
  conIcono(btn, `Activar ${costo}`, tipo)
  btn.disabled = actual.ocupado || saldo < costo
  btn.onclick = () => mejorar(tipo)

  p.append(ops, btn)
  if (saldo < costo) p.appendChild(el('small', 'mejora-falta', `Te faltan ${costo - saldo}`))
  return p
}

// ---------- acciones (las valida el servidor) ----------
async function mejorar(tipo) {
  const sesion = actual
  if (!sesion || sesion.ocupado) return
  const id = sesion.carta.id
  const antes = estado.robots.get(id)
  sesion.ocupado = true; pintar()
  const { data, error } = await supabase.rpc('mejorar_robot', { p_carta: id, p_tipo: tipo, p_modo: sesion.sel[tipo] })
  sesion.ocupado = false
  if (error) { aviso(error.message, 'error'); if (actual === sesion) pintar(); return }

  estado.robots.set(id, data.robot)
  estado.jugador.creditos = data.saldo_creditos
  estado.jugador.monedas = data.saldo_monedas
  pintarSaldo()
  sesion.subieron = new Set(STATS.map((s) => s.k).filter((k) => data.robot[k] > antes[k]))
  aviso(data.llego_al_maximo ? '🏆 ¡Nivel máximo! Poder desbloqueado y +2 energías' : `✅ Robot mejorado (+${data.puntos} puntos)`, 'ok')
  document.dispatchEvent(new Event('robots-cambio'))
  if (actual === sesion) pintar()
}

async function recargar() {
  const sesion = actual
  if (!sesion || sesion.ocupado) return
  const id = sesion.carta.id
  sesion.ocupado = true; pintar()
  const { data, error } = await supabase.rpc('recargar_energia', { p_carta: id })
  sesion.ocupado = false
  if (error) { aviso(error.message, 'error'); if (actual === sesion) pintar(); return }

  estado.robots.set(id, data.robot)
  estado.jugador.creditos = data.saldo_creditos
  pintarSaldo()
  aviso(`⚡ Energía recargada (−${data.costo} créditos)`, 'ok')
  if (actual === sesion) pintar()
}