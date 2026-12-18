// Lee las imagenes de img/cartas y crea el SQL para agregarlas a la tabla "cartas".
// Uso (en la carpeta del proyecto):   node herramientas/generar_sql_cartas.js
// Resultado: database/09_cartas_nuevas.sql  -> se pega en Supabase > SQL Editor > Run.
// Se puede ejecutar cuantas veces quieras: las cartas que ya existen NO se duplican; si ya estaban,
// se les corrige rareza/archivo y se activan, pero su nombre no se toca.
//
// Nombre de cada archivo:  NUMERO_CODIGO_nombre.webp      ejemplo: 48_PR_atom.webp
// Codigos: CO comun | SB superbot | PR premium | EV evento | CP campeon
const fs = require('fs')
const path = require('path')

const RAREZAS = { CO: 'comun', SB: 'superbot', PR: 'premium', EV: 'evento', CP: 'campeon' }
// Rango de numeros que corresponde a cada rareza (para avisarte si algo no cuadra)
const RANGOS = { comun: [1, 27], superbot: [28, 46], premium: [47, 66], evento: [67, 84], campeon: [85, 90] }

const carpeta = path.join(__dirname, '..', 'img', 'cartas')
const salida = path.join(__dirname, '..', 'database', '09_cartas_nuevas.sql')

// Nombres que no salen bien solo con el nombre del archivo
const NOMBRES_ESPECIALES = { dj_electrix: 'DJ Electrix' }

// "bio_war" -> "Bio War", "tri-gore" -> "Tri-Gore"
function nombreBonito(crudo) {
  if (NOMBRES_ESPECIALES[crudo]) return NOMBRES_ESPECIALES[crudo]
  return crudo
    .replace(/_/g, ' ')
    .split(' ')
    .map((p) => p.split('-').map((x) => x.charAt(0).toUpperCase() + x.slice(1)).join('-'))
    .join(' ')
}

const archivos = fs.readdirSync(carpeta).map((f) => f.normalize('NFC')).filter((f) => /\.(webp|png|jpg|jpeg)$/i.test(f))
const filas = []
const vistos = new Map()
const avisos = []

for (const archivo of archivos) {
  const m = archivo.match(/^(\d+)_([A-Za-z]{2})_(.+)\.(webp|png|jpg|jpeg)$/)
  if (!m) { avisos.push(`NOMBRE RARO (se salta): ${archivo}  -> debe ser NUMERO_CODIGO_nombre.webp`); continue }
  const id = Number(m[1])
  const codigo = m[2].toUpperCase()
  const rareza = RAREZAS[codigo]
  if (!rareza) { avisos.push(`CODIGO DESCONOCIDO "${m[2]}" (se salta): ${archivo}`); continue }
  const [min, max] = RANGOS[rareza]
  if (id < min || id > max) avisos.push(`OJO: ${archivo} -> el numero ${id} no esta en el rango de ${rareza} (${min}-${max})`)
  if (vistos.has(id)) { avisos.push(`NUMERO REPETIDO ${id}: ${vistos.get(id)} y ${archivo} (se usa el primero)`); continue }
  vistos.set(id, archivo)
  const q = (t) => `'${t.replace(/'/g, "''")}'`
  filas.push({ id, sql: `  (${id}, ${q(rareza)}, ${q(nombreBonito(m[3]))}, ${q(archivo)})` })
}

filas.sort((a, b) => a.id - b.id)

const sql = [
  '-- Las 90 cartas de robots, generadas desde img/cartas (ejecutar en Supabase > SQL Editor > Run).',
  '-- Se pueden ejecutar varias veces: no duplica nada; corrige archivo/rareza y activa las cartas.',
  'insert into public.cartas (id, rareza, nombre, archivo) values',
  filas.map((f) => f.sql).join(',\n'),
  'on conflict (id) do update set',
  '  rareza  = excluded.rareza,',
  '  archivo = excluded.archivo,',
  '  activa  = true;',
  '',
  '-- Comprobacion: debe salir cada rareza con todas sus cartas activas',
  '-- (comun 27, superbot 19, premium 20, evento 18, campeon 6  =  90)',
  'select rareza, count(*) as cartas, count(*) filter (where activa) as activas',
  '  from public.cartas group by rareza',
  "  order by array_position(array['comun','superbot','premium','evento','campeon'], rareza);",
  ''
].join('\n')

fs.writeFileSync(salida, sql, 'utf8')
console.log(`Listo: ${filas.length} cartas -> ${path.relative(process.cwd(), salida)}`)
avisos.forEach((a) => console.log('  ' + a))
console.log('Revisa los nombres del SQL antes de pegarlo (los que no salgan bien se corrigen en NOMBRES_ESPECIALES).')
