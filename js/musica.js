// MUSICA DE FONDO + SONIDO DE CLICK
// - Suena sola al entrar (los navegadores solo dejan sonar despues del primer toque/click; si el intento
//   automatico es bloqueado, empieza en tu primer click).
// - Orden al azar sin repetir: cuando termina una empieza otra distinta; al acabar las 6 se vuelve a barajar.
// - Boton 🔊/🔇 para silenciar (se recuerda). Click suave en cada boton (generado por codigo, no necesita archivo).
//
// CAMBIA AQUI los nombres de tus canciones (carpeta "musica/" al lado de index.html):
const CANCIONES = [
  'musica/Bad Meets Evil - Fast Lane ft. Eminem.mp3',
  'musica/Fast Lane.mp3',
  'musica/Give It A Go.mp3',
  'musica/Styles of Beyond - Nine Thou.mp3',
  'musica/The Shaft.mp3',
  'musica/Till I Collapse.mp3'
]
const VOLUMEN_MUSICA = 0.35
const VOLUMEN_CLICK = 0.25

const leer = (k) => { try { return localStorage.getItem(k) } catch { return null } }
const guardar = (k, v) => { try { localStorage.setItem(k, v) } catch { /* nada */ } }
const leerS = (k) => { try { return sessionStorage.getItem(k) } catch { return null } }
const guardarS = (k, v) => { try { sessionStorage.setItem(k, v) } catch { /* nada */ } }

let silencio = leer('musica_silencio') === '1'
const audio = new Audio()
audio.volume = VOLUMEN_MUSICA
audio.preload = 'auto'
let bolsa = []          // canciones que faltan por sonar en esta vuelta
let ultima = -1
let empezo = false

function barajar() {
  bolsa = CANCIONES.map((_, i) => i)
  for (let i = bolsa.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [bolsa[i], bolsa[j]] = [bolsa[j], bolsa[i]]
  }
  // que la primera de la nueva vuelta no sea la que acaba de sonar
  if (bolsa.length > 1 && bolsa[0] === ultima) [bolsa[0], bolsa[1]] = [bolsa[1], bolsa[0]]
}

function siguiente(fallos = 0) {
  if (!CANCIONES.length || fallos >= CANCIONES.length) return
  if (!bolsa.length) barajar()
  ultima = bolsa.shift()
  audio.src = CANCIONES[ultima]
  audio.play().catch(() => {})
  guardarS('musica_pista', String(ultima))
}

audio.addEventListener('ended', () => siguiente())
let seguidos = 0
audio.addEventListener('error', () => { seguidos++; siguiente(seguidos) })   // si un archivo no existe, salta a otro
audio.addEventListener('playing', () => { seguidos = 0 })

function empezar() {
  if (empezo || silencio) return
  empezo = true
  // si vienes de otra pagina de la web, sigue en la misma cancion
  const previa = Number(leerS('musica_pista'))
  if (Number.isInteger(previa) && CANCIONES[previa] && leerS('musica_pista') !== null) {
    bolsa = CANCIONES.map((_, i) => i).filter((i) => i !== previa)
    ultima = previa
    audio.src = CANCIONES[previa]
    audio.currentTime = Number(leerS('musica_tiempo')) || 0
    audio.play().catch(() => { empezo = false })
    return
  }
  siguiente()
  // si el navegador lo bloqueo, se reintenta en el primer gesto
  audio.play().catch(() => { empezo = false })
}

// ---------- click suave (WebAudio) ----------
let ctx = null
function click() {
  if (silencio) return
  try {
    ctx = ctx || new (window.AudioContext || window.webkitAudioContext)()
    if (ctx.state === 'suspended') ctx.resume()
    const t = ctx.currentTime
    const o = ctx.createOscillator()
    const g = ctx.createGain()
    o.type = 'triangle'
    o.frequency.setValueAtTime(880, t)
    o.frequency.exponentialRampToValueAtTime(440, t + 0.07)
    g.gain.setValueAtTime(VOLUMEN_CLICK, t)
    g.gain.exponentialRampToValueAtTime(0.001, t + 0.09)
    o.connect(g).connect(ctx.destination)
    o.start(t)
    o.stop(t + 0.1)
  } catch { /* sin audio: no pasa nada */ }
}

// ---------- boton de silencio ----------
function pintarBoton(b) { b.textContent = silencio ? '🔇' : '🔊'; b.title = silencio ? 'Activar sonido' : 'Silenciar' }

function ponerBoton() {
  if (document.getElementById('btn-musica')) return
  const b = document.createElement('button')
  b.id = 'btn-musica'
  b.type = 'button'
  b.className = 'chico secundario btn-musica'
  pintarBoton(b)
  b.addEventListener('click', () => {
    silencio = !silencio
    guardar('musica_silencio', silencio ? '1' : '0')
    pintarBoton(b)
    if (silencio) audio.pause()
    else if (empezo) audio.play().catch(() => {})
    else empezar()
  })
  document.body.appendChild(b)
}

export function iniciarMusica() {
  ponerBoton()
  // sonido al tocar cualquier boton
  document.addEventListener('click', (e) => { if (e.target.closest('button, .menu button, [role="button"]')) click() }, true)
  // primer gesto: arranca la musica
  const gesto = () => { empezar(); if (empezo) { document.removeEventListener('pointerdown', gesto, true); document.removeEventListener('keydown', gesto, true) } }
  document.addEventListener('pointerdown', gesto, true)
  document.addEventListener('keydown', gesto, true)
  empezar()      // intento automatico (funciona si el navegador ya te dio permiso)
  document.addEventListener('visibilitychange', () => { if (document.hidden) guardarS('musica_tiempo', String(audio.currentTime || 0)) })
  window.addEventListener('pagehide', () => guardarS('musica_tiempo', String(audio.currentTime || 0)))
}
