-- ALBUM ROBOTS - Script 21: ajuste de precios, venta de repetidas y minijuegos
-- Pegar completo en Supabase > SQL Editor > Run.
-- Solo cambia VALORES de la tabla configuracion (no toca funciones ni tablas). Se puede ejecutar de nuevo sin romper nada.
--
-- CAMBIA:
--   1. Precio de las cartas de la tienda (en CREDITOS). Son PRECIOS FIJOS por rareza: el 50% de las ofertas
--      relampago (script 23) se aplica encima, asi que en oferta cuestan la mitad.
--        Basica (Comun) 20 | Media (SuperBot) 80 | Premium 250
--   2. Precio de venta de repetidas (en MONEDAS)
--   3. Minijuegos: 10 oportunidades por juego y por dia, y tope de 40 creditos por dia
-- NO CAMBIA: probabilidades de sobres, precio de sobres, lotes, paquetes.

begin;

-- 1. Tienda (solo hay 3 secciones: Basica = Comun, Media = SuperBot, Premium = Premium)
update public.configuracion
   set valor = '{"comun":20,"superbot":80,"premium":250}'::jsonb
 where clave = 'precio_tienda';

-- 2. Venta de repetidas
update public.configuracion
   set valor = '{"comun":20,"superbot":60,"premium":240,"evento":300,"campeon":500}'::jsonb
 where clave = 'precio_venta';

-- 3. Minijuegos (con 90 cartas se baja el tope de creditos diario)
update public.configuracion set valor = jsonb_set(valor, '{limite_dia}', '10')   where clave = 'minijuegos';
update public.configuracion set valor = jsonb_set(valor, '{creditos_dia}', '40') where clave = 'minijuegos';

commit;

notify pgrst, 'reload schema';

-- Comprobar:
--   select clave, valor from public.configuracion where clave in ('precio_tienda','precio_venta','minijuegos');
