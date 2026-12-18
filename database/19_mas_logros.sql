-- ALBUM ROBOTS - Script 19: logros nuevos (cartas, rarezas, cartas de evento, duelos, rachas)
-- Pegar completo en Supabase > SQL Editor > Run (despues del script 18). Se puede ejecutar de nuevo sin romper nada.
-- No hace falta tocar la pagina: los logros nuevos aparecen solos en Perfil. Nadie pierde progreso.
--
-- Formato de un premio: {"creditos":10,"monedas":100,"sobres":1}

begin;

-- 1. NUEVOS CONTADORES (lo que puede medir un logro) ---------------------------------------------
-- Se agregan a los que ya existian: distintas, comunes, superbots, premiums, campeones, figuras_evento, duelos_jugados, duelos_ganados.
create or replace function public.contador_logro(uid uuid, p_contador text)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v int;
begin
  if p_contador = 'pegadas' then
    select count(*) into v from public.inventario where jugador_id = uid and pegada and carta_id <= 90;
  elsif p_contador = 'hojas' then
    -- 10 hojas de 9 cartas: hoja = (numero - 1) / 9. Una hoja esta completa cuando tiene sus 9 cartas pegadas.
    select count(*) into v from (
      select (carta_id - 1) / 9 as pg
        from public.inventario where jugador_id = uid and pegada and carta_id <= 90
       group by 1 having count(*) = 9
    ) y;
  elsif p_contador = 'distintas' then
    select count(*) into v from public.inventario where jugador_id = uid and cantidad > 0;
  elsif p_contador in ('comunes', 'superbots', 'premiums', 'campeones') then
    select count(*) into v from public.inventario i join public.cartas c on c.id = i.carta_id
     where i.jugador_id = uid and i.cantidad > 0
       and c.rareza = case p_contador when 'comunes' then 'comun' when 'superbots' then 'superbot'
                                      when 'premiums' then 'premium' else 'campeon' end;
  elsif p_contador = 'figuras_evento' then
    -- cartas de Evento y Campeon que tienes (de las 24 que salen en los eventos diarios)
    select count(*) into v from public.inventario i join public.cartas c on c.id = i.carta_id
     where i.jugador_id = uid and i.cantidad > 0 and c.rareza in ('evento', 'campeon');
  elsif p_contador = 'duelos_jugados' then
    select count(*) into v from public.duelos where (a = uid or b = uid) and estado = 'terminado';
  elsif p_contador = 'duelos_ganados' then
    select count(*) into v from public.duelos where ganador = uid and estado = 'terminado';
  elsif p_contador = 'amigos' then
    select count(*) into v from public.amistades where estado = 'aceptada' and (de = uid or para = uid);
  elsif p_contador = 'racha_max' then
    select racha_max into v from public.jugadores where id = uid;
  else
    select valor into v from public.progreso where jugador_id = uid and clave = p_contador;
  end if;
  return coalesce(v, 0);
end;
$$;

-- 2. LOGROS NUEVOS ----------------------------------------------------------------------------------
insert into public.logros_def (clave, titulo, descripcion, emoji, contador, meta, premio, orden) values
  -- cartas distintas
  ('distintas_25',  'Primeras 25',          'Consigue 25 cartas distintas',               '🃏', 'distintas',        25, '{"creditos":5}', 110),
  ('distintas_50',  'Medio camino',         'Consigue 50 cartas distintas',               '🃏', 'distintas',        50, '{"creditos":10}', 111),
  ('distintas_75',  'Gran colección',       'Consigue 75 cartas distintas',               '🃏', 'distintas',        75, '{"creditos":15,"sobres":1}', 112),
  -- por rareza
  ('comunes_10',    'Comunes I',            'Consigue 10 cartas Comunes distintas',        '⚙️', 'comunes',          10, '{"creditos":4}', 120),
  ('comunes_27',    'Comunes completas',    'Consigue las 27 cartas Comunes',              '⚙️', 'comunes',          27, '{"creditos":20,"sobres":1}', 121),
  ('superbots_5',   'SuperBots I',          'Consigue 5 cartas SuperBot distintas',        '🔷', 'superbots',         5, '{"creditos":10}', 122),
  ('superbots_19',  'SuperBots completos',  'Consigue las 19 cartas SuperBot',             '🔷', 'superbots',        19, '{"creditos":50,"sobres":2}', 123),
  ('premiums_5',    'Premium I',            'Consigue 5 cartas Premium distintas',         '🌟', 'premiums',          5, '{"creditos":20}', 124),
  ('premiums_20',   'Premium completos',    'Consigue las 20 cartas Premium',              '🌟', 'premiums',         20, '{"creditos":80,"sobres":4}', 125),
  -- cartas de Evento y Campeon (se ganan en los eventos diarios de 2 horas; son 24 en total)
  ('eventos_1',     'Primera carta de evento', 'Gana tu primera carta en un evento diario',    '🎉', 'figuras_evento',  1, '{"creditos":10}', 130),
  ('eventos_5',     'Fiel a los eventos',   'Gana 5 cartas de Evento o Campeón',          '🎉', 'figuras_evento',    5, '{"creditos":30}', 131),
  ('eventos_10',    'Cazador de eventos',   'Gana 10 cartas de Evento o Campeón',         '🎉', 'figuras_evento',   10, '{"creditos":60,"sobres":2}', 132),
  ('eventos_24',    'Coleccionista de eventos', 'Consigue las 24 cartas de Evento y Campeón', '🏅', 'figuras_evento',   24, '{"creditos":150,"sobres":5}', 133),
  -- duelos con tus amigos
  ('duelos_1',      'Primer duelo',         'Termina un duelo con un amigo',             '⚔️', 'duelos_jugados',    1, '{"creditos":3}', 140),
  ('duelos_10',     'Duelista',             'Termina 10 duelos con tus amigos',            '⚔️', 'duelos_jugados',   10, '{"creditos":10}', 141),
  ('duelos_50',     'Veteranos',            'Termina 50 duelos con tus amigos',            '⚔️', 'duelos_jugados',   50, '{"creditos":30,"sobres":1}', 142),
  ('duelos_g1',     'Primera victoria',     'Gana un duelo a un amigo',                  '🏆', 'duelos_ganados',    1, '{"creditos":5}', 143),
  ('duelos_g10',    'Ganador',              'Gana 10 duelos a tus amigos',                 '🏆', 'duelos_ganados',   10, '{"creditos":15}', 144),
  ('duelos_g25',    'Campeón de duelos', 'Gana 25 duelos a tus amigos',                 '🏆', 'duelos_ganados',   25, '{"creditos":40,"sobres":2}', 145),
  -- dias de racha reclamados en total (aunque se haya roto la racha)
  ('rachatot_30',   'Un mes reclamando',    'Reclama la racha 30 días en total',          '📅', 'racha_reclamada',  30, '{"creditos":10}', 150),
  ('rachatot_100',  'Cien días reclamados', 'Reclama la racha 100 días en total',         '📅', 'racha_reclamada', 100, '{"creditos":30,"sobres":1}', 151),
  ('rachatot_365',  'Un año jugando',       'Reclama la racha 365 días en total',         '📅', 'racha_reclamada', 365, '{"creditos":150,"sobres":5}', 152),
  -- amigos
  ('amigos_10',     'Gran equipo',          'Ten 10 amigos',                              '🤝', 'amigos',            10, '{"creditos":15,"sobres":1}', 62),
  -- misiones
  ('misiones_250',  'Incansable',           'Reclama 250 misiones',                       '✅', 'mision_reclamada', 250, '{"creditos":40,"sobres":2}', 102)
on conflict (clave) do update
  set titulo = excluded.titulo, descripcion = excluded.descripcion, emoji = excluded.emoji,
      contador = excluded.contador, meta = excluded.meta, premio = excluded.premio, orden = excluded.orden;

commit;

notify pgrst, 'reload schema';

-- ============================================================================================
-- COMANDOS UTILES
-- ============================================================================================
-- Cambiar el premio de un logro:   update public.logros_def set premio = '{"creditos":10}' where clave = 'duelos_g10';
-- Cambiar lo que hay que lograr:   update public.logros_def set meta = 20 where clave = 'duelos_g10';
-- Quitar un logro:                 delete from public.logros_def where clave = 'duelos_g10';
-- Lo que puede medir un logro (columna "contador"): sobre_abierto, pegadas, hojas, distintas, comunes, superbots,
--   premiums, campeones, figuras_evento, duelos_jugados, duelos_ganados, intercambio, carta_vendida, carta_comprada,
--   minijuego_jugado, mision_reclamada, racha_reclamada, racha_max.
