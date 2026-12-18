// ALBUM: 10 hojas de 9 cartas (90 cartas de robots), en orden de numero:
// 1-27 Comunes, 28-46 SuperBot, 47-66 Premium, 67-84 Evento, 85-90 Campeon.
// Las de Evento y Campeon se ganan en los eventos diarios (2 horas, se ven en Inicio).
import { supabase } from './supabase.js'
import { estado, rutaCarta, cargarInventario } from './estado.js'
import { aviso } from './ui.js'

export const TOTAL = 90
const rango = (a, b) => Array.from({ length: b - a + 1 }, (_, i) => a + i)

const BASE = Array.from({ length: 10 }, (_, i) => rango(i * 9 + 1, i * 9 + 9))

// Cartas que se ganan en los eventos (editable en la tabla "configuracion", clave evento_cartas)
export const idsEvento = () => {
  const c = estado.config.evento_cartas
  return Array.isArray(c) && c.length ? c : rango(67, 90)
}

export function paginas() { return BASE }

const NOMBRES = { comun: 'Común', superbot: 'SuperBot', premium: 'Premium', evento: 'Evento', campeon: 'Campeón' }

// Rareza de una carta: la de la base de datos; si aun no existe, se deduce por el numero
export function rarezaDe(id) {
  const c = estado.cartas.find((x) => x.id === id)
  if (c) return c.rareza
  if (id <= 27) return 'comun'
  if (id <= 46) return 'superbot'
  if (id <= 66) return 'premium'
  if (id <= 84) return 'evento'
  return 'campeon'
}

// Texto que se ve en el hueco y en el titulo de la hoja
export function etiquetaDe(id) { return NOMBRES[rarezaDe(id)] }

let pagina = 0
let recien = null   // carta recien pegada (para animarla)

const $ = (id) => document.getElementById(id)
function el(tag, clase, texto) {
  const e = document.createElement(tag)
  if (clase) e.className = clase
  if (texto !== undefined) e.textContent = texto
  return e
}

export function irACarta(id) {
  pagina = Math.max(0, paginas().findIndex((p) => p.includes(id)))
  renderAlbum()
}

export async function pegarCarta(id) {
  const { error } = await supabase.rpc('pegar_carta', { p_carta: id })
  if (error) { aviso(error.message, 'error'); return false }
  recien = id
  await cargarInventario()
  document.dispatchEvent(new Event('inventario-cambio'))
  return true
}

// Desde "Figuras": abre la hoja correcta, espera un instante y pega con animacion
export async function pegarConAnimacion(id) {
  irACarta(id)
  await new Promise((r) => setTimeout(r, 450))
  return pegarCarta(id)
}

function cambiarPagina(delta) {
  const nueva = pagina + delta
  if (nueva < 0 || nueva >= paginas().length) return
  pagina = nueva
  renderAlbum(delta > 0 ? 'der' : 'izq')
}

export function renderAlbum(direccion) {
  const cont = $('album')
  cont.innerHTML = ''

  const hojas = paginas()
  if (pagina >= hojas.length) pagina = hojas.length - 1
  const pegadas = [...estado.inventario.entries()].filter(([id, i]) => i.pegada && id <= TOTAL).length
  const ids = hojas[pagina]

  // barra superior
  const barra = el('div', 'album-barra')
  const prev = el('button', 'chico', '◀'); prev.disabled = pagina === 0; prev.onclick = () => cambiarPagina(-1)
  const sig = el('button', 'chico', '▶'); sig.disabled = pagina === hojas.length - 1; sig.onclick = () => cambiarPagina(1)
  const titulo = el('div', 'album-titulo')
  titulo.append(el('strong', '', `Hoja ${pagina + 1} de ${hojas.length}`))
  const rarezas = [...new Set(ids.map(etiquetaDe))].join(' · ')
  titulo.append(el('small', '', rarezas))
  barra.append(prev, titulo, sig)
  cont.appendChild(barra)

  // progreso
  const prog = el('div', 'progreso')
  const relleno = el('div', 'progreso-relleno')
  relleno.style.width = `${(pegadas / TOTAL) * 100}%`
  prog.appendChild(relleno)
  cont.append(prog, el('p', 'progreso-texto', `Pegadas: ${pegadas} de ${TOTAL}`))

  // hoja con huecos
  const hoja = el('div', `hoja g9`)
  if (direccion) hoja.classList.add(direccion === 'der' ? 'entra-der' : 'entra-izq')

  for (const id of ids) {
    const carta = estado.cartas.find((c) => c.id === id)
    const inv = estado.inventario.get(id)
    const tiene = (inv?.cantidad ?? 0) > 0
    const pegada = inv?.pegada ?? false

    const slot = el('div', 'hueco')
    slot.dataset.rareza = rarezaDe(id)
    if (idsEvento().includes(id)) slot.classList.add('evento')

    if (pegada && carta) {
      slot.classList.add('lleno')
      if (id === recien) slot.classList.add('recien')
      const img = el('img'); img.loading = 'lazy'; img.src = rutaCarta(carta.archivo); img.alt = carta.nombre
      slot.appendChild(img)
      slot.classList.add('ampliable')
      slot.onclick = () => verDeCerca(carta, inv)
    } else if (tiene && carta) {
      slot.classList.add('listo')
      const img = el('img', 'fantasma'); img.loading = 'lazy'; img.src = rutaCarta(carta.archivo); img.alt = carta.nombre
      slot.append(img, el('span', 'etiqueta', 'Toca para pegar'))
      slot.onclick = () => pegarCarta(id)
    } else {
      slot.append(el('span', 'numero', `#${id}`), el('span', 'rareza-txt', etiquetaDe(id)))
    }
    hoja.appendChild(slot)
  }
  cont.appendChild(hoja)
  if (ids.some((id) => idsEvento().includes(id))) {
    cont.appendChild(el('p', 'nota-evento', '🎉 Las cartas de Evento y Campeón se ganan completando las misiones del evento diario de 2 horas (lo ves en Inicio).'))
  }
  recien = null

  // deslizar para pasar de hoja (celular)
  let x0 = null
  hoja.addEventListener('touchstart', (e) => (x0 = e.touches[0].clientX), { passive: true })
  hoja.addEventListener('touchend', (e) => {
    if (x0 === null) return
    const dx = e.changedTouches[0].clientX - x0
    if (Math.abs(dx) > 60) cambiarPagina(dx < 0 ? 1 : -1)
    x0 = null
  })
}

// Al tocar una carta pegada se ve en grande (usa la misma ventana que "Mis figuras")
function verDeCerca(c, inv) {
  const $m = (id) => document.getElementById(id)
  $m('modal-img').src = rutaCarta(c.archivo)
  $m('modal-img').classList.add('grande')
  $m('modal-titulo').textContent = `#${c.id} · ${c.nombre}`
  $m('modal-info').textContent = `${etiquetaDe(c.id)} · Tienes ${inv?.cantidad ?? 1}`
  $m('modal-pegar').hidden = true
  $m('modal-ir').hidden = true
  $m('modal').hidden = false
}
