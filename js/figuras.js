// FIGURAS: las cartas que ya tienes (para ver, pegar y, despues, intercambiar)
import { estado, rutaCarta } from './estado.js'
import { pegarConAnimacion, irACarta } from './album.js'
import { abrirFicha, cerrarFicha } from './ficha.js'
import { mostrarVista, subAlbum } from './nav.js'

const $ = (id) => document.getElementById(id)
let filtro = 'porpegar'   // 'porpegar' | 'repetidas' (las ya pegadas se ven en las hojas del Album)
function el(tag, clase, texto) {
  const e = document.createElement(tag)
  if (clase) e.className = clase
  if (texto !== undefined) e.textContent = texto
  return e
}

// (la ventana de la carta ahora vive en js/ficha.js; se deja esta funcion para no tocar app.js)
export function iniciarFiguras() {}

export function renderFiguras() {
  const cont = $('figuras')
  cont.innerHTML = ''

  const mias = estado.cartas.filter((c) => (estado.inventario.get(c.id)?.cantidad ?? 0) > 0)
  const porPegar = mias.filter((c) => !estado.inventario.get(c.id).pegada)
  const repetidas = mias.filter((c) => estado.inventario.get(c.id).cantidad > 1)

  // globitos: cuantas figuras estan esperando ser pegadas
  for (const id of ['badge-sub-figuras', 'badge-album']) {
    const b = $(id)
    if (b) { b.textContent = porPegar.length > 99 ? '99+' : String(porPegar.length); b.hidden = porPegar.length === 0 }
  }

  const chips = el('div', 'chips')
  const defs = [['porpegar', `Por pegar (${porPegar.length})`], ['repetidas', `Repetidas (${repetidas.length})`]]
  for (const [clave, texto] of defs) {
    const b = el('button', filtro === clave ? 'chip-filtro activo' : 'chip-filtro', texto)
    b.onclick = () => { filtro = clave; renderFiguras() }
    chips.appendChild(b)
  }
  cont.appendChild(chips)

  const lista = filtro === 'repetidas' ? repetidas : porPegar
  if (!lista.length) {
    cont.appendChild(el('p', 'vacio', filtro === 'repetidas'
      ? 'No tienes cartas repetidas por ahora.'
      : mias.length ? '¡Todo lo que tienes ya está pegado en tu álbum!' : 'Aún no tienes figuras. ¡Abre un sobre!'))
    return
  }

  const grid = el('div', 'grid')
  for (const c of lista) {
    const inv = estado.inventario.get(c.id)
    const slot = el('div', 'slot')
    slot.dataset.rareza = c.rareza
    const img = el('img'); img.loading = 'lazy'; img.src = rutaCarta(c.archivo); img.alt = c.nombre
    slot.append(img, el('span', 'num', `#${c.id}`))
    if (inv.cantidad > 1) slot.appendChild(el('span', 'repetidas', `×${inv.cantidad - 1}`))
    if (!inv.pegada) slot.appendChild(el('span', 'porpegar', 'Por pegar'))
    slot.onclick = () => abrirDetalle(c)
    grid.appendChild(slot)
  }
  cont.appendChild(grid)
}

function abrirDetalle(c) {
  const inv = estado.inventario.get(c.id)
  const ir = () => { cerrarFicha(); mostrarVista('album'); subAlbum('hojas') }
  abrirFicha(c, inv, {
    pegar: inv.pegada ? null : async () => { ir(); await pegarConAnimacion(c.id) },
    ir: inv.pegada ? () => { ir(); irACarta(c.id) } : null
  })
}
