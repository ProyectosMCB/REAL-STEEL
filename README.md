# Álbum de Robots

Álbum de 90 cartas de robots (antes Álbum Brawl). Misma web, mismas funciones; cambian cartas, rarezas, evento y amigos.

## Puesta en marcha
1. Crea tu proyecto en Supabase y pega **Project URL** y **Publishable key** en `js/supabase.js` (ahora tiene los del proyecto anterior).
2. Abre la carpeta en VS Code con **Live Server** (los módulos JS no cargan con doble clic).
3. En Supabase > SQL Editor, pega **en orden y una sola vez cada uno**:
   **01, 02, 03, 04, 05, 07, 09, 10, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23**
   (se eliminaron los antiguos 06, 08 y 11; el 16 ahora es "Amigos" y el 10 es "Evento diario").
   Después del 09 sale una tabla de comprobación: comun 27, superbot 19, premium 20, evento 18, campeon 6.
4. Importante: el script 10 fija **hoy** como día en que sale la primera carta del evento (`evento_ancla`).

## Las 90 cartas (`img/cartas/NUMERO_CODIGO_nombre.webp`)
| Código | Rareza | Cartas | Números | Dónde se consiguen |
|---|---|---|---|---|
| CO | Común | 27 | 1-27 | sobres (96%), tienda Básica |
| SB | SuperBot | 19 | 28-46 | sobres (3%), tienda Media |
| PR | Premium | 20 | 47-66 | sobres (1%), tienda Premium |
| EV | Evento | 18 | 67-84 | solo eventos diarios |
| CP | Campeón | 6 | 85-90 | solo eventos diarios |

Álbum: 10 hojas de 9 cartas, en orden de número. Para cambiar una imagen o agregar más: `node herramientas/generar_sql_cartas.js` genera de nuevo `database/09_cartas_nuevas.sql`.
Los 5 archivos que venían como "(2)/(3)" eran robots distintos y se llamaron por el nombre impreso en la carta: Rises, Midas Prime, Cardinal Atom, Terror (Premium) y Sandstorm.

## Sobres y tienda
- Sobre = 2 cartas + recursos (igual que antes). Probabilidades en `configuracion` > `probabilidades_sobre`: `{"comun":96,"superbot":3,"premium":1}`.
- Tienda, cartas de la hora (créditos, precios **fijos**; la oferta relámpago los baja a la mitad): Básica = solo Comunes (20), Media = solo SuperBot (80), Premium = solo Premium (250). Claves `precio_tienda` y `tienda_secciones`.
- Venta de repetidas (monedas): `precio_venta`.

## Evento diario (script 10)
- Todos los días, **20:00 a 22:00 hora de Lima** (`evento_hora`, `evento_horas`), regala **1 carta** de Evento o Campeón.
- Orden fijo en `evento_cartas` (24 ids: 3 de Evento y 1 de Campeón, repetido 6 veces). Una carta no vuelve a salir hasta dar la vuelta a las 24; entonces vuelve la primera.
- 3 misiones cortas en orden (abre 1 sobre, pega 1 carta, juega 2 minijuegos) y luego se reclama la carta. Si ya la tenías, recibes una copia más.
- Modo prueba y comandos útiles al final del script 10.

## Amigos (script 16)
Agrega a todos los que quieras con su ID. Con cada amigo: chat privado, apodo, intercambio de repetidas y duelos. Se puede quitar un amigo. Duelos: un solo duelo en curso por jugador a la vez.

## Minijuegos, ruleta, logros
- Minijuegos iguales con premios menores (máx. 40-70 monedas por partida, tope de 40 créditos al día). Editables en `configuracion` > `minijuegos` (scripts 14 y 21).
- Ruleta sin cambios.
- Logros adaptados a 90 cartas / 10 hojas, con logros nuevos por rareza (Comunes, SuperBots, Premium, Campeones) y de cartas de evento.

## Imágenes de interfaz
`img/ui/` (reverso, sobre, monedas, créditos) son genéricas; reemplázalas por las tuyas con el mismo nombre.
