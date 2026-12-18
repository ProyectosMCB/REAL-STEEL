-- ALBUM ROBOTS - Script 22: logros nuevos
-- Pegar completo en Supabase > SQL Editor > Run (despues del script 21). Se puede ejecutar de nuevo sin romper nada.
-- No hace falta tocar la pagina ni ninguna funcion: los logros nuevos aparecen solos en Perfil, y nadie pierde progreso.
-- Solo usa contadores que ya existen (sobres, pegadas, hojas, distintas, rarezas, eventos, duelos, intercambios,
-- ventas, tienda, minijuegos, misiones, racha y paquetes).
--
-- Formato de un premio: {"creditos":10,"monedas":100,"sobres":1}

begin;

insert into public.logros_def (clave, titulo, descripcion, emoji, contador, meta, premio, orden) values
  -- sobres
  ('sobres_10',      'Aprendiz de sobres',     'Abre 10 sobres',                              '📦', 'sobre_abierto',     10, '{"creditos":3}', 0),
  ('sobres_50',      'Abridor constante',      'Abre 50 sobres',                              '📦', 'sobre_abierto',     50, '{"creditos":10}', 0),
  ('sobres_150',     'Abridor veterano',       'Abre 150 sobres',                             '🎁', 'sobre_abierto',    150, '{"creditos":25,"sobres":2}', 0),
  ('sobres_1000',    'Dueño de los sobres',    'Abre 1000 sobres',                            '🎁', 'sobre_abierto',   1000, '{"creditos":150,"sobres":10}', 0),
  -- album
  ('pegadas_20',     'Álbum en marcha',        'Pega 20 cartas en el álbum',                  '📖', 'pegadas',           20, '{"creditos":4}', 0),
  ('pegadas_45',     'Álbum a medias',         'Pega 45 cartas en el álbum',                  '📖', 'pegadas',           45, '{"creditos":10}', 0),
  ('pegadas_75',     'Álbum avanzado',         'Pega 75 cartas en el álbum',                  '📖', 'pegadas',           75, '{"creditos":18,"sobres":1}', 0),
  ('hojas_7',        'Siete hojas',            'Completa 7 hojas',                            '📄', 'hojas',              7, '{"creditos":20,"sobres":1}', 0),
  -- cartas distintas y rarezas
  ('distintas_10',   'Primeras 10',            'Consigue 10 cartas distintas',                '🃏', 'distintas',         10, '{"creditos":2}', 0),
  ('distintas_90',   'Colección completa',     'Consigue las 90 cartas distintas',            '🃏', 'distintas',         90, '{"creditos":60,"sobres":3}', 0),
  ('comunes_20',     'Comunes II',             'Consigue 20 cartas Comunes distintas',        '⚙️', 'comunes',           20, '{"creditos":10}', 0),
  ('superbots_10',   'SuperBots II',           'Consigue 10 cartas SuperBot distintas',       '🔷', 'superbots',         10, '{"creditos":25,"sobres":1}', 0),
  ('premiums_10',    'Premium II',             'Consigue 10 cartas Premium distintas',        '🌟', 'premiums',          10, '{"creditos":40,"sobres":2}', 0),
  ('premiums_1',     'Primera carta Premium',  'Consigue tu primera carta Premium',           '🌟', 'premiums',           1, '{"creditos":5}', 0),
  -- campeones
  ('campeones_1',   'Primer campeón',         'Consigue tu primera carta de Campeón',        '👑', 'campeones',          1, '{"creditos":15}', 0),
  ('campeones_3',   'Tres campeones',         'Consigue 3 cartas de Campeón',                '👑', 'campeones',          3, '{"creditos":40,"sobres":2}', 0),
  ('campeones_6',   'Todos los campeones',    'Consigue las 6 cartas de Campeón',            '👑', 'campeones',          6, '{"creditos":100,"sobres":4}', 0),
  -- cartas de evento
  ('eventos_3',      'Tres cartas de evento',  'Gana 3 cartas de Evento o Campeón',           '🎉', 'figuras_evento',     3, '{"creditos":15}', 0),
  -- duelos
  ('duelos_25',      'Rivales',                'Termina 25 duelos con tus amigos',             '⚔️', 'duelos_jugados',    25, '{"creditos":15}', 0),
  ('duelos_g5',      'Ganando terreno',        'Gana 5 duelos a tus amigos',                   '🏆', 'duelos_ganados',     5, '{"creditos":8}', 0),
  ('duelos_g50',     'Maestro del duelo',      'Gana 50 duelos a tus amigos',                  '🏆', 'duelos_ganados',    50, '{"creditos":60,"sobres":3}', 0),
  -- intercambios, ventas y tienda
  ('trueque_5',      'Negociante',             'Haz 5 intercambios',                          '🔁', 'intercambio',        5, '{"creditos":5}', 0),
  ('trueque_50',     'Magnate del trueque',    'Haz 50 intercambios',                         '🔁', 'intercambio',       50, '{"creditos":40,"sobres":3}', 0),
  ('ventas_10',      'Primeras ventas',        'Vende 10 cartas repetidas',                   '💰', 'carta_vendida',     10, '{"creditos":3}', 0),
  ('ventas_50',      'Vendedor constante',     'Vende 50 cartas repetidas',                   '💰', 'carta_vendida',     50, '{"creditos":8}', 0),
  ('ventas_250',     'Mercader',               'Vende 250 cartas repetidas',                  '💰', 'carta_vendida',    250, '{"creditos":25,"sobres":2}', 0),
  ('tienda_25',      'Comprador',              'Compra 25 cartas en la tienda',               '🛒', 'carta_comprada',    25, '{"creditos":8}', 0),
  ('tienda_100',     'Cliente VIP',            'Compra 100 cartas en la tienda',              '🛒', 'carta_comprada',   100, '{"creditos":25,"sobres":2}', 0),
  ('paquetes_1',     'Primer paquete',         'Compra tu primer paquete de monedas',         '💎', 'paquete_comprado',   1, '{"creditos":2}', 0),
  ('paquetes_5',     'Inversionista',          'Compra 5 paquetes de monedas',                '💎', 'paquete_comprado',   5, '{"creditos":5}', 0),
  ('paquetes_20',    'Gran inversionista',     'Compra 20 paquetes de monedas',               '💎', 'paquete_comprado',  20, '{"creditos":15,"sobres":1}', 0),
  -- minijuegos
  ('juegos_10',      'Calentando',             'Juega 10 minijuegos',                         '🎮', 'minijuego_jugado',  10, '{"creditos":2}', 0),
  ('juegos_50',      'Aficionado',             'Juega 50 minijuegos',                         '🎮', 'minijuego_jugado',  50, '{"creditos":8}', 0),
  ('juegos_1000',    'Rey de los minijuegos',  'Juega 1000 minijuegos',                       '🕹️', 'minijuego_jugado', 1000, '{"creditos":60,"sobres":3}', 0),
  -- misiones
  ('misiones_10',    'Primeras misiones',      'Reclama 10 misiones',                         '✅', 'mision_reclamada',  10, '{"creditos":3}', 0),
  ('misiones_50',    'Misión cumplida',        'Reclama 50 misiones',                         '✅', 'mision_reclamada',  50, '{"creditos":10}', 0),
  -- racha
  ('racha_3',        'Buen comienzo',          'Llega a una racha de 3 días',                 '🔥', 'racha_max',          3, '{"creditos":2}', 0),
  ('racha_21',       'Tres semanas',           'Llega a una racha de 21 días',                '🔥', 'racha_max',         21, '{"creditos":20,"sobres":1}', 0),
  ('racha_200',      'Doscientos días',        'Llega a una racha de 200 días',               '🔥', 'racha_max',        200, '{"creditos":200,"sobres":8}', 0),
  ('rachatot_60',    'Dos meses reclamando',   'Reclama la racha 60 días en total',           '📅', 'racha_reclamada',   60, '{"creditos":20}', 0),
  ('rachatot_200',   'Doscientos días reclamados', 'Reclama la racha 200 días en total',      '📅', 'racha_reclamada',  200, '{"creditos":80,"sobres":3}', 0)
on conflict (clave) do update
  set titulo = excluded.titulo, descripcion = excluded.descripcion, emoji = excluded.emoji,
      contador = excluded.contador, meta = excluded.meta, premio = excluded.premio;

-- Reordena TODOS los logros: agrupados por lo que miden y de menor a mayor meta (asi salen ordenados en Perfil)
with o as (
  select clave,
         (case contador
            when 'sobre_abierto'     then 1  when 'pegadas'          then 2  when 'hojas'            then 3
            when 'comunes'           then 4  when 'distintas'        then 5  when 'superbots'        then 6
            when 'premiums'          then 7  when 'campeones'        then 8  when 'figuras_evento'   then 9
            when 'intercambio'       then 10 when 'amigos'           then 11 when 'racha_max'        then 12
            when 'racha_reclamada'   then 13 when 'carta_vendida'    then 14 when 'carta_comprada'   then 15
            when 'paquete_comprado'  then 16 when 'minijuego_jugado' then 17 when 'mision_reclamada' then 18
            when 'duelos_jugados'    then 19 when 'duelos_ganados'   then 20 else 99 end) * 100
         + row_number() over (partition by contador order by meta, clave) as n
    from public.logros_def)
update public.logros_def d set orden = o.n from o where o.clave = d.clave;

commit;

notify pgrst, 'reload schema';

-- Ver cuantos logros hay:
--   select count(*) from public.logros_def;
-- Cambiar el premio de un logro:   update public.logros_def set premio = '{"creditos":10}' where clave = 'racha_21';
-- Cambiar lo que hay que lograr:   update public.logros_def set meta = 30 where clave = 'racha_21';
-- Quitar un logro:                 delete from public.logros_def where clave = 'racha_21';
