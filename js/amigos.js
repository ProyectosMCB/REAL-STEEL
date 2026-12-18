// AMIGOS: agrega a todos los que quieras (con su ID) + apodo + chat + intercambio + duelos con cada amigo.
// Las reglas las pone el servidor (database/04 y 16_amigos.sql).
import { supabase } from './supabase.js'
import { estado, rutaCarta, cargarInventario } from './estado.js'
import { mostrarResultado } from './popup.js'
import { el, aviso, copiar } from './ui.js'
import { iniciarDuelos, renderDuelos, duelosVisible, pendientesDuelos, retarA } from './duelos.js'

const $ = (id) => document.getElementById(id)
let sub = 'amigos'                                  // 'amigos' | 'chat' | 'intercambio' | 'duelos'
let vistaActual = ''
let amigos = { amigos: [], recibidas: [], enviadas: [] }
let inter = { recibidos: [], enviados: [], historial: [] }
let nuevo = { amigo: null, repes: [], ofrece: null, pide: null, cargando: false }
let chatCon = null                                  // jugador con quien chateas
let ocupado = false

const carta = (id) => estado.cartas.find((c) => c.id === id)
const amigoDe = (jugador) => amigos.amigos.find((f) => f.jugador === jugador) ?? null
const sinLeerTotal = () => amigos.amigos.reduce((t, f) => t + (f.sin_leer || 0), 0)
const nom = (f) => f.apodo || f.nombre                // como lo llamas tu
const copias = (id) => estado.inventario.get(id)?.cantidad ?? 0
const misRepetidas = () => estado.cartas.filter((c) => copias(c.id) > 1)

export function iniciarAmigos() {
  document.querySelectorAll('#subtabs button').forEach((b) => {
    b.onclick = () => {
      sub = b.dataset.sub
      render()
      if (sub === 'chat') cargarChat(true)
    }
  })
  // al abrir la pantalla se actualiza; mientras la app esta visible, cada 30 s
  document.addEventListener('vista', (e) => {
    vistaActual = e.detail
    duelosVisible(vistaActual === 'amigos' && sub === 'duelos')
    if (e.detail === 'amigos') { cargarTodo(); if (sub === 'chat') cargarChat(true) }
  })
  document.addEventListener('inventario-cambio', render)
  document.addEventListener('duelos-cambio', render)      // globito de duelos (reto nuevo, tu turno, resultado)
  setInterval(() => { if (!document.hidden) cargarTodo() }, 30000)
  // el chat se actualiza cada 4 s solo mientras esta abierto
  setInterval(() => { if (!document.hidden && vistaActual === 'amigos' && sub === 'chat') cargarChat(false) }, 4000)
  cargarTodo()
  iniciarDuelos()
}

// Botones de la lista de amigos: ir al chat / intercambio / duelo con ese amigo
function irA(destino, f) {
  sub = destino
  if (destino === 'chat') { chatCon = f.jugador; cargarChat(true) }
  else if (destino === 'intercambio') elegirAmigo(f.jugador)
  else if (destino === 'duelos') retarA(f.jugador)
  render()
}

async function cargarTodo() {
  const [a, i] = await Promise.all([supabase.rpc('ver_amigos'), supabase.rpc('ver_intercambios')])
  if (a.error || i.error) {
    $('amigos-contenido').textContent = 'No se pudo cargar: ' + (a.error || i.error).message
    return
  }
  amigos = a.data
  inter = i.data
  // si el amigo elegido ya no es amigo, se limpia la seleccion
  if (nuevo.amigo && !amigoDe(nuevo.amigo)) resetNuevo()
  if (chatCon && !amigoDe(chatCon)) chatCon = null
  render()
}

function resetNuevo() { nuevo = { amigo: null, repes: [], ofrece: null, pide: null, cargando: false } }

// Ejecuta una llamada al servidor mostrando el error si falla
async function llamar(nombre, args) {
  if (ocupado) return null
  ocupado = true
  const { data, error } = await supabase.rpc(nombre, args)
  ocupado = false
  if (error) { aviso(error.message, 'error'); return null }
  return data ?? true
}

// ---------- piezas visuales ----------
function miniCarta(id, { elegida = false, nueva = false, extra = '', onclick = null } = {}) {
  const c = carta(id)
  const caja = el('div', 'mini' + (elegida ? ' elegida' : '') + (onclick ? ' tocable' : ''))
  caja.dataset.rareza = c?.rareza ?? ''
  if (c) {
    const img = el('img'); img.loading = 'lazy'; img.src = rutaCarta(c.archivo); img.alt = c.nombre
    caja.appendChild(img)
  } else {
    caja.appendChild(el('div', 'mini-vacia', `#${id}`))
  }
  caja.appendChild(el('span', 'mini-num', `#${id}`))
  if (extra) caja.appendChild(el('span', 'mini-extra', extra))
  if (nueva) caja.appendChild(el('span', 'mini-nueva', 'Nueva'))
  if (onclick) caja.onclick = onclick
  return caja
}

function avatar(nombre) {
  return el('div', 'avatar', (nombre || '?').trim().charAt(0).toUpperCase())
}

function fila(nombre, sub2, botones) {
  const f = el('div', 'persona')
  const info = el('div', 'persona-info')
  info.append(el('strong', '', nombre), el('small', '', sub2))
  const acc = el('div', 'persona-acciones')
  acc.append(...botones)
  f.append(avatar(nombre), info, acc)
  return f
}

function boton(texto, clase, fn) {
  const b = el('button', clase ? `chico ${clase}` : 'chico', texto)
  b.onclick = async () => { b.disabled = true; try { await fn() } finally { b.disabled = false } }
  return b
}

function panel(titulo, contador) {
  const p = el('section', 'panel')
  const h = el('h2', '', titulo)
  if (contador !== undefined) h.appendChild(el('span', 'contador', String(contador)))
  p.appendChild(h)
  return p
}

function insignia(id, n) {
  const b = $(id)
  if (!b) return
  b.textContent = n > 99 ? '99+' : String(n)
  b.hidden = n === 0
}

// ---------- dibujo principal ----------
export function render() {
  const cont = $('amigos-contenido')
  if (!cont) return
  cont.replaceChildren()

  const pendAmigos = amigos.recibidas.length
  const pendInter = inter.recibidos.length
  const sinLeer = sinLeerTotal()
  const pendDuelos = pendientesDuelos()
  insignia('badge-amigos', pendAmigos + pendInter + sinLeer + pendDuelos)
  insignia('badge-sub-duelos', pendDuelos)
  insignia('badge-sub-amigos', pendAmigos)
  insignia('badge-sub-chat', sinLeer)
  insignia('badge-sub-inter', pendInter)
  document.querySelectorAll('#subtabs button').forEach((b) => b.classList.toggle('activo', b.dataset.sub === sub))

  duelosVisible(vistaActual === 'amigos' && sub === 'duelos')
  if (sub === 'amigos') renderAmigos(cont)
  else if (sub === 'chat') renderChat(cont)
  else if (sub === 'duelos') renderDuelos(cont)
  else renderIntercambio(cont)
}

// ---------- apartado AMIGOS ----------
function selectorAmigos(cont, actual, alElegir) {
  const chips = el('div', 'chips')
  for (const f of amigos.amigos) {
    const b = el('button', f.jugador === actual ? 'chip-filtro activo' : 'chip-filtro', nom(f))
    if (f.sin_leer && sub === 'chat') b.appendChild(el('i', 'badge', String(f.sin_leer)))
    b.onclick = () => alElegir(f)
    chips.appendChild(b)
  }
  cont.appendChild(chips)
}

function renderAmigos(cont) {
  const j = estado.jugador

  // mi ID
  const pid = panel('Tu ID')
  const caja = el('div', 'mi-id')
  caja.append(el('span', 'codigo', j.codigo))
  caja.append(boton('Copiar', '', async () => {
    aviso((await copiar(j.codigo)) ? 'ID copiado' : 'No se pudo copiar', 'ok')
  }))
  pid.append(caja, el('small', 'nota', 'Pásale este ID a tus amigos para que te agreguen.'))
  cont.appendChild(pid)

  // agregar amigo
  const pag = panel('Agregar amigo')
  const form = el('form', 'agregar')
  const inp = el('input'); inp.placeholder = 'ID de tu amigo (6 letras)'; inp.maxLength = 6
  inp.autocomplete = 'off'; inp.autocapitalize = 'characters'; inp.spellcheck = false
  const env = el('button', '', 'Enviar'); env.type = 'submit'
  form.append(inp, env)
  form.onsubmit = async (e) => {
    e.preventDefault()
    const codigo = inp.value.trim()
    if (!codigo) return
    env.disabled = true
    const r = await llamar('enviar_solicitud', { p_codigo: codigo })
    env.disabled = false
    if (r) {
      aviso(r.estado === 'aceptada' ? `¡Ahora eres amigo de ${r.nombre}! 🤝` : `Solicitud enviada a ${r.nombre}`, 'ok')
      inp.value = ''
      await cargarTodo()
    }
  }
  pag.append(form, el('small', 'nota', 'Puedes agregar a todos los amigos que quieras.'))
  cont.appendChild(pag)

  // solicitudes recibidas
  if (amigos.recibidas.length) {
    const p = panel('Quieren ser tus amigos 🤝', amigos.recibidas.length)
    for (const s of amigos.recibidas) {
      p.appendChild(fila(s.nombre, `ID ${s.codigo}`, [
        boton('Aceptar', 'exito', async () => {
          if (await llamar('responder_solicitud', { p_id: s.id, p_aceptar: true })) { aviso(`¡Ahora eres amigo de ${s.nombre}! 🤝`, 'ok'); await cargarTodo() }
        }),
        boton('Rechazar', 'secundario', async () => {
          if (await llamar('responder_solicitud', { p_id: s.id, p_aceptar: false })) await cargarTodo()
        })
      ]))
    }
    cont.appendChild(p)
  }

  // solicitudes enviadas
  if (amigos.enviadas.length) {
    const p = panel('Solicitudes enviadas', amigos.enviadas.length)
    for (const s of amigos.enviadas) {
      p.appendChild(fila(s.nombre, `ID ${s.codigo} · esperando que acepte`, [
        boton('Cancelar', 'secundario', async () => {
          if (await llamar('quitar_amistad', { p_id: s.id })) await cargarTodo()
        })
      ]))
    }
    cont.appendChild(p)
  }

  // mis amigos
  const lista = panel('Mis amigos', amigos.amigos.length)
  if (!amigos.amigos.length) lista.appendChild(el('p', 'vacio', 'Aún no tienes amigos. ¡Agrega a alguien con su ID!'))
  for (const f of amigos.amigos) {
    const sub2 = (f.apodo ? `${f.nombre} · ` : '') + `ID ${f.codigo}` + (f.me_dice ? ` · te dice "${f.me_dice}"` : '')
    const fl = fila(nom(f), sub2, [])
    const acc = fl.querySelector('.persona-acciones')
    const chat = boton('💬', '', async () => irA('chat', f)); chat.title = 'Chat'
    if (f.sin_leer) chat.appendChild(el('i', 'badge', String(f.sin_leer)))
    const cambio = boton('🔁', 'secundario', async () => irA('intercambio', f)); cambio.title = 'Intercambiar'
    const duelo = boton('⚔️', 'secundario', async () => irA('duelos', f)); duelo.title = 'Retar a un duelo'
    const mas = boton('✏️', 'secundario', async () => {
      const ap = prompt(`¿Cómo le dices a ${f.nombre}? (vacío = quitar apodo)`, f.apodo ?? '')
      if (ap === null) return
      if ((await llamar('poner_apodo', { p_amistad: f.id, p_apodo: ap })) !== null) { aviso('Apodo guardado', 'ok'); await cargarTodo() }
    }); mas.title = 'Apodo'
    const quitar = boton('✖', 'secundario', async () => {
      if (!confirm(`¿Quitar a ${f.nombre} de tus amigos?`)) return
      if (await llamar('quitar_amistad', { p_id: f.id })) { aviso('Amigo eliminado', 'ok'); await cargarTodo() }
    }); quitar.title = 'Quitar amigo'
    acc.append(chat, cambio, duelo, mas, quitar)
    lista.appendChild(fl)
  }
  cont.appendChild(lista)
}

// ---------- apartado CHAT ----------
// El chat se guarda en un nodo propio para no perder lo que estas escribiendo cuando la pantalla se redibuja.
let chat = { nodo: null, lista: null, input: null, mensajes: [], ultimo: 0, leidoHasta: 0, cargando: false, con: null }

function renderChat(cont) {
  if (!amigos.amigos.length) {
    const p = panel('Chat')
    p.appendChild(el('p', 'vacio', 'Cuando tengas amigos podrán chatear aquí 💬'))
    cont.appendChild(p)
    return
  }
  if (!chatCon) chatCon = amigos.amigos[0].jugador
  selectorAmigos(cont, chatCon, (f) => { chatCon = f.jugador; cargarChat(true); render() })
  const f = amigoDe(chatCon)
  if (chat.con !== chatCon) { chat.mensajes = []; chat.ultimo = 0; chat.leidoHasta = 0; chat.con = chatCon }
  if (!chat.nodo) construirChat()
  chat.titulo.textContent = `💬 ${nom(f)}`
  cont.appendChild(chat.nodo)
  pintarMensajes()
}

function construirChat() {
  const nodo = el('section', 'panel chat')
  const titulo = el('h2', '', '')
  const lista = el('div', 'chat-lista')
  const form = el('form', 'chat-form')
  const input = el('input'); input.placeholder = 'Escribe un mensaje...'; input.maxLength = 500
  input.autocomplete = 'off'; input.style.textTransform = 'none'; input.style.letterSpacing = 'normal'
  const env = el('button', '', 'Enviar'); env.type = 'submit'
  form.append(input, env)
  form.onsubmit = async (e) => {
    e.preventDefault()
    const t = input.value.trim()
    if (!t) return
    env.disabled = true
    const f0 = amigoDe(chatCon)
    if (!f0) return
    const { error } = await supabase.rpc('enviar_mensaje', { p_amistad: f0.id, p_texto: t })
    env.disabled = false
    if (error) { aviso(error.message, 'error'); return }
    input.value = ''
    input.focus()
    await cargarChat(false)
  }
  nodo.append(titulo, lista, form)
  chat = { ...chat, nodo, titulo, lista, input }
}

async function cargarChat(abajo) {
  const f = amigoDe(chatCon ?? amigos.amigos[0]?.jugador)
  if (chat.cargando || !f) return
  if (chat.con !== f.jugador) { chat.mensajes = []; chat.ultimo = 0; chat.leidoHasta = 0; chat.con = f.jugador }
  chat.cargando = true
  const { data, error } = await supabase.rpc('ver_chat', { p_amistad: f.id, p_desde: chat.ultimo })
  chat.cargando = false
  if (error || chat.con !== f.jugador) return
  const nuevos = data.mensajes ?? []
  const cambio = nuevos.length > 0 || data.leido_hasta !== chat.leidoHasta
  chat.leidoHasta = data.leido_hasta
  if (nuevos.length) {
    chat.mensajes = chat.mensajes.concat(nuevos).slice(-300)
    chat.ultimo = chat.mensajes[chat.mensajes.length - 1].id
  }
  // ya se leyeron: se apaga el aviso de mensajes sin leer de ese amigo
  if (f.sin_leer) { f.sin_leer = 0; render(); return }
  if (cambio || abajo) pintarMensajes(abajo)
}

function pintarMensajes(forzarAbajo = false) {
  if (!chat.lista || !chat.lista.isConnected) return
  const l = chat.lista
  const pegado = forzarAbajo || l.scrollHeight - l.scrollTop - l.clientHeight < 60
  l.replaceChildren()
  if (!chat.mensajes.length) l.appendChild(el('p', 'vacio', 'Todavía no hay mensajes. ¡Escribe el primero! 💬'))
  for (const m of chat.mensajes) {
    const b = el('div', 'burbuja ' + (m.mio ? 'mia' : 'suya'))
    b.appendChild(el('span', 'burbuja-texto', m.texto))     // textContent: no interpreta HTML
    const hora = new Date(m.creado_en).toLocaleTimeString('es-PE', { hour: '2-digit', minute: '2-digit' })
    b.appendChild(el('small', 'burbuja-hora', m.mio && m.id <= chat.leidoHasta ? `${hora} ✓✓` : hora))
    l.appendChild(b)
  }
  if (pegado) l.scrollTop = l.scrollHeight
}

// ---------- apartado INTERCAMBIO ----------
async function elegirAmigo(jugadorId) {
  nuevo = { amigo: jugadorId, repes: [], ofrece: null, pide: null, cargando: true }
  render()
  const { data, error } = await supabase.rpc('ver_repetidas', { p_jugador: jugadorId })
  if (nuevo.amigo !== jugadorId) return        // el usuario ya eligio a otro amigo
  nuevo.cargando = false
  if (error) { aviso(error.message, 'error'); resetNuevo() } else { nuevo.repes = data }
  render()
}

function renderIntercambio(cont) {
  // propuestas recibidas
  if (inter.recibidos.length) {
    const p = panel('Te proponen', inter.recibidos.length)
    for (const t of inter.recibidos) {
      const tengo = copias(t.pide) > 1
      const caja = el('div', 'trato')
      caja.appendChild(el('p', 'trato-quien', `${t.nombre} quiere cambiar`))
      const par = el('div', 'trato-par')
      par.append(
        trozo('Te da', miniCarta(t.ofrece, { nueva: copias(t.ofrece) === 0 })),
        el('span', 'flecha', '⇄'),
        trozo('Tú das', miniCarta(t.pide))
      )
      caja.appendChild(par)
      if (!tengo) caja.appendChild(el('small', 'aviso-chico', 'Ya no tienes esa carta repetida.'))
      const acc = el('div', 'botones')
      const ok = boton('Aceptar', 'exito', async () => {
        const r = await llamar('responder_intercambio', { p_id: t.id, p_aceptar: true })
        if (r) {
          await cargarInventario()
          if (r.carta) mostrarResultado({ cartas: [r.carta], texto: '¡Intercambio hecho! Toca la carta' })
          document.dispatchEvent(new Event('inventario-cambio'))
          await cargarTodo()
        }
      })
      ok.disabled = !tengo
      acc.append(ok, boton('Rechazar', 'secundario', async () => {
        if (await llamar('responder_intercambio', { p_id: t.id, p_aceptar: false })) await cargarTodo()
      }))
      caja.appendChild(acc)
      p.appendChild(caja)
    }
    cont.appendChild(p)
  }

  // proponer uno nuevo
  const pn = panel('Proponer intercambio')
  pn.appendChild(el('small', 'nota arriba', 'Solo se cambian cartas repetidas, una por una, y siempre te quedas con tu copia pegada.'))

  if (!amigos.amigos.length) {
    pn.appendChild(el('p', 'vacio', 'Primero agrega amigos en la pestaña Amigos.'))
    cont.appendChild(pn)
  } else {
    if (!nuevo.amigo) queueMicrotask(() => elegirAmigo(amigos.amigos[0].jugador))   // por defecto, el primer amigo
    selectorAmigos(pn, nuevo.amigo, (f) => elegirAmigo(f.jugador))
    if (nuevo.amigo) {
      const amigo = amigoDe(nuevo.amigo)

      pn.appendChild(el('p', 'paso', `1 · Qué quieres de ${nom(amigo)}`))
      if (nuevo.cargando) {
        pn.appendChild(el('p', 'vacio', 'Cargando...'))
      } else if (!nuevo.repes.length) {
        pn.appendChild(el('p', 'vacio', `${nom(amigo)} no tiene cartas repetidas por ahora.`))
      } else {
        const g = el('div', 'grid-mini')
        for (const r of nuevo.repes) {
          g.appendChild(miniCarta(r.carta_id, {
            elegida: nuevo.pide === r.carta_id,
            nueva: copias(r.carta_id) === 0,
            extra: `×${r.repetidas}`,
            onclick: () => { nuevo.pide = nuevo.pide === r.carta_id ? null : r.carta_id; render() }
          }))
        }
        pn.appendChild(g)
      }

      pn.appendChild(el('p', 'paso', '2 · Qué le das tú'))
      const mias = misRepetidas()
      if (!mias.length) {
        pn.appendChild(el('p', 'vacio', 'No tienes cartas repetidas para ofrecer.'))
      } else {
        const g = el('div', 'grid-mini')
        for (const c of mias) {
          g.appendChild(miniCarta(c.id, {
            elegida: nuevo.ofrece === c.id,
            extra: `×${copias(c.id) - 1}`,
            onclick: () => { nuevo.ofrece = nuevo.ofrece === c.id ? null : c.id; render() }
          }))
        }
        pn.appendChild(g)
      }

      const enviar = el('button', 'grande', 'Proponer intercambio')
      enviar.disabled = !(nuevo.pide && nuevo.ofrece)
      enviar.onclick = async () => {
        enviar.disabled = true
        const r = await llamar('proponer_intercambio', { p_para: nuevo.amigo, p_ofrece: nuevo.ofrece, p_pide: nuevo.pide })
        if (r) {
          aviso(`Propuesta enviada a ${nom(amigo)}`, 'ok')
          resetNuevo()
          await cargarTodo()
        } else enviar.disabled = false
      }
      pn.appendChild(enviar)
    }
    cont.appendChild(pn)
  }

  // propuestas enviadas
  if (inter.enviados.length) {
    const p = panel('Esperando respuesta', inter.enviados.length)
    for (const t of inter.enviados) {
      const caja = el('div', 'trato')
      caja.appendChild(el('p', 'trato-quien', `Para ${t.nombre}`))
      const par = el('div', 'trato-par')
      par.append(
        trozo('Das', miniCarta(t.ofrece)),
        el('span', 'flecha', '⇄'),
        trozo('Pides', miniCarta(t.pide))
      )
      caja.appendChild(par)
      const acc = el('div', 'botones')
      acc.appendChild(boton('Cancelar', 'secundario', async () => {
        if (await llamar('cancelar_intercambio', { p_id: t.id })) await cargarTodo()
      }))
      caja.appendChild(acc)
      p.appendChild(caja)
    }
    cont.appendChild(p)
  }

  // historial
  if (inter.historial.length) {
    const p = panel('Últimos intercambios')
    for (const h of inter.historial) {
      const f = el('div', 'hist')
      const ok = h.estado === 'aceptado'
      const dado = carta(h.di), recibido = carta(h.recibi)
      f.append(
        el('span', ok ? 'sello ok' : 'sello no', ok ? 'Hecho' : 'Rechazado'),
        el('span', 'hist-texto', ok
          ? `${h.nombre}: diste ${dado?.nombre ?? '#' + h.di} y recibiste ${recibido?.nombre ?? '#' + h.recibi}`
          : `${h.nombre}: ${dado?.nombre ?? '#' + h.di} por ${recibido?.nombre ?? '#' + h.recibi}`)
      )
      p.appendChild(f)
    }
    cont.appendChild(p)
  }
}

function trozo(titulo, nodo) {
  const t = el('div', 'trozo')
  t.append(el('small', '', titulo), nodo)
  return t
}