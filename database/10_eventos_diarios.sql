-- ALBUM ROBOTS - Script 10: EVENTO DIARIO (dura 2 horas, regala 1 carta de Evento o Campeon)
-- Pegar completo en Supabase > SQL Editor > Run (una sola vez, despues del script 09)
-- No borra tablas ni datos. Se puede ejecutar de nuevo sin romper nada.
--
-- Como funciona:
--  * TODOS LOS DIAS hay un evento de 2 horas (por defecto de 20:00 a 22:00, hora de Lima).
--  * Cada evento regala UNA sola carta, que sale de la lista "evento_cartas" (las 18 de Evento + las 6 Campeon = 24 cartas).
--  * Es un BUCLE: la lista se recorre en orden, un dia cada carta. Una carta no vuelve a salir hasta que
--    pasan las 24 y entonces vuelve a empezar por la primera. (carta del dia = (dia - dia_ancla) modulo 24)
--  * Para ganarla hay que completar las 3 misiones del evento (se desbloquean una tras otra) dentro de las 2 horas
--    y reclamar la carta. Si ya la tenias, recibes una copia mas (sirve para intercambiar o vender).
--  * Las cartas de Evento y Campeon NO salen en sobres ni en la tienda: solo aqui.
--
-- Todo es editable sin tocar codigo (tabla "configuracion"):
--   evento_hora   = hora de inicio en Lima (0-23)           por defecto 20
--   evento_horas  = duracion en horas                        por defecto 2
--   evento_ancla  = dia en que sale la 1.a carta de la lista (se pone solo al ejecutar este script: HOY)
--   evento_cartas = orden en que salen las cartas (ids)
-- Modo PRUEBA al final del archivo, para probar el evento sin esperar a las 20:00.

begin;

-- 1. CONFIGURACION --------------------------------------------------------------------
insert into public.configuracion (clave, valor) values
  ('evento_hora',   '20'),
  ('evento_horas',  '2'),
  -- 18 de Evento (67-84) y 6 Campeon (85-90) mezcladas: 3 de Evento y 1 Campeon, y asi 6 veces
  ('evento_cartas', '[67,68,69,85, 70,71,72,86, 73,74,75,87, 76,77,78,88, 79,80,81,89, 82,83,84,90]')
on conflict (clave) do nothing;

insert into public.configuracion (clave, valor)
values ('evento_ancla', to_jsonb(to_char(public.hoy_lima(), 'YYYY-MM-DD')))
on conflict (clave) do nothing;

-- 2. TABLAS ---------------------------------------------------------------------------
create table if not exists public.evento_misiones_def (
  orden   int primary key check (orden between 1 and 20),
  titulo  text  not null,
  evento  text  not null,           -- lo que hay que hacer: sobre_abierto, carta_pegada, minijuego_jugado, ... (ver registrar_evento)
  meta    int   not null check (meta > 0),
  premio  jsonb not null            -- {"monedas":150,"creditos":2,"sobres":1}
);

create table if not exists public.eventos_jugador (
  jugador_id       uuid not null references public.jugadores(id) on delete cascade,
  evento           text not null,   -- '2026-12-18' (dia del evento) o 'prueba'
  paso             int  not null default 0,   -- misiones ya reclamadas
  progreso         int  not null default 0,   -- avance de la mision actual
  figura_reclamada boolean not null default false,
  figura_carta     int references public.cartas(id),
  primary key (jugador_id, evento)
);

alter table public.evento_misiones_def enable row level security;
alter table public.eventos_jugador     enable row level security;

-- Las 3 misiones (cortas, para que se puedan hacer en 2 horas, en este orden). Para cambiarlas: update en esta tabla.
insert into public.evento_misiones_def (orden, titulo, evento, meta, premio) values
  (1, 'Abre 1 sobre',                 'sobre_abierto',    1, '{"monedas":100}'),
  (2, 'Pega 1 carta en el álbum',     'carta_pegada',     1, '{"monedas":150,"creditos":2}'),
  (3, 'Juega 2 minijuegos',           'minijuego_jugado', 2, '{"monedas":250,"sobres":1}')
on conflict (orden) do nothing;

-- 3. FUNCIONES INTERNAS -------------------------------------------------------------------
-- Cual es el evento actual (o el proximo si ahora no hay uno): {id, inicio, fin, prueba, carta, indice, total}
create or replace function public.evento_calendario()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  cfg    jsonb;
  cartas jsonb;
  ini    timestamptz;
  fin    timestamptz;
  hora   int;
  horas  int;
  ancla  date;
  d      date;
  i      int;
  n      int;
  idx    int;
  hoy    date := public.hoy_lima();
begin
  select valor into cartas from public.configuracion where clave = 'evento_cartas';
  cartas := coalesce(cartas, '[]'::jsonb);
  n := jsonb_array_length(cartas);

  -- modo prueba: si existe la clave evento_prueba, ese evento manda mientras no termine
  select valor into cfg from public.configuracion where clave = 'evento_prueba';
  if cfg is not null and cfg ->> 'inicio' is not null then
    ini := (cfg ->> 'inicio')::timestamptz;
    fin := ini + make_interval(hours => coalesce((cfg ->> 'horas')::int, 2));
    if now() < fin then
      return jsonb_build_object('id', 'prueba', 'inicio', ini, 'fin', fin, 'prueba', true,
                                'carta', coalesce((cfg ->> 'carta')::int, (cartas ->> 0)::int),
                                'indice', 1, 'total', n);
    end if;
  end if;

  select (valor #>> '{}')::int into hora  from public.configuracion where clave = 'evento_hora';
  select (valor #>> '{}')::int into horas from public.configuracion where clave = 'evento_horas';
  select (valor #>> '{}')::date into ancla from public.configuracion where clave = 'evento_ancla';
  hora  := least(23, greatest(0, coalesce(hora, 20)));
  horas := greatest(1, coalesce(horas, 2));
  ancla := coalesce(ancla, hoy);

  -- el evento de ayer (si cruza la medianoche), el de hoy o el de manana: el primero que todavia no termino
  for i in -1 .. 1 loop
    d   := hoy + i;
    ini := (d::timestamp + make_interval(hours => hora)) at time zone 'America/Lima';
    fin := ini + make_interval(hours => horas);
    exit when now() < fin;
  end loop;

  idx := case when n > 0 then (((d - ancla) % n) + n) % n else 0 end;   -- posicion en el bucle (0 = primera carta)

  return jsonb_build_object('id', to_char(d, 'YYYY-MM-DD'), 'inicio', ini, 'fin', fin, 'prueba', false,
                            'carta', case when n > 0 then (cartas ->> idx)::int else null end,
                            'indice', idx + 1, 'total', n);
end;
$$;

-- Suma avance a la mision actual del evento (solo si el evento esta abierto y la mision coincide)
create or replace function public.evento_sumar(uid uuid, p_evento text, n int default 1)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  cal jsonb := public.evento_calendario();
  eid text  := cal ->> 'id';
  e   public.eventos_jugador%rowtype;
  d   public.evento_misiones_def%rowtype;
begin
  if now() < (cal ->> 'inicio')::timestamptz or now() >= (cal ->> 'fin')::timestamptz then
    return;
  end if;

  insert into public.eventos_jugador (jugador_id, evento) values (uid, eid) on conflict do nothing;
  select * into e from public.eventos_jugador where jugador_id = uid and evento = eid for update;

  select * into d from public.evento_misiones_def where orden = e.paso + 1;
  if not found or d.evento <> p_evento then
    return;
  end if;

  update public.eventos_jugador set progreso = least(progreso + n, d.meta)
   where jugador_id = uid and evento = eid;

  -- se borran los eventos viejos (mas de 30 dias) para que la tabla no crezca
  delete from public.eventos_jugador
   where jugador_id = uid and evento ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
     and evento < to_char(public.hoy_lima() - 30, 'YYYY-MM-DD');
end;
$$;

-- registrar_evento ahora tambien avisa al evento diario (el resto queda igual que en el script 7)
create or replace function public.registrar_evento(uid uuid, p_evento text, n int default 1)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  hoy date := public.hoy_lima();
  sem date := date_trunc('week', public.hoy_lima()::timestamp)::date;
begin
  insert into public.progreso (jugador_id, clave, valor) values (uid, p_evento, n)
  on conflict (jugador_id, clave) do update set valor = public.progreso.valor + n;

  perform public.asegurar_misiones(uid);

  update public.misiones_jugador m
     set progreso = least(m.progreso + n, d.meta)
    from public.misiones_def d
   where m.jugador_id = uid and m.mision = d.clave and d.evento = p_evento
     and not m.reclamada
     and m.periodo = case when d.tipo = 'diaria' then hoy else sem end;

  perform public.evento_sumar(uid, p_evento, n);
end;
$$;

-- 4. FUNCIONES PARA LA PAGINA ----------------------------------------------------------------
create or replace function public.ver_evento()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid     uuid := auth.uid();
  cal     jsonb;
  ini     timestamptz;
  fin     timestamptz;
  activo  boolean;
  e       public.eventos_jugador%rowtype;
  cfg     jsonb;
  total   int;
  tengo   int;
  carta   jsonb := null;
  mis     jsonb;
  paso    int;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;

  cal := public.evento_calendario();
  ini := (cal ->> 'inicio')::timestamptz;
  fin := (cal ->> 'fin')::timestamptz;
  activo := now() >= ini and now() < fin;

  select valor into cfg from public.configuracion where clave = 'evento_cartas';
  cfg := coalesce(cfg, '[]'::jsonb);
  select count(*) into total from public.evento_misiones_def;

  select * into e from public.eventos_jugador where jugador_id = uid and evento = (cal ->> 'id');
  paso := coalesce(e.paso, 0);

  select count(*) into tengo
    from jsonb_array_elements_text(cfg) x
    join public.inventario i on i.carta_id = x::int and i.jugador_id = uid and i.cantidad > 0;

  -- la carta de este evento (se muestra tambien antes de que empiece)
  select jsonb_build_object('id', c.id, 'nombre', c.nombre, 'rareza', c.rareza, 'archivo', c.archivo,
                            'la_tengo', exists (select 1 from public.inventario i
                                                 where i.jugador_id = uid and i.carta_id = c.id and i.cantidad > 0))
    into carta from public.cartas c where c.id = (cal ->> 'carta')::int;

  select coalesce(jsonb_agg(jsonb_build_object(
           'orden', d.orden, 'titulo', d.titulo, 'meta', d.meta, 'premio', d.premio,
           'estado', case when d.orden <= paso then 'reclamada'
                          when d.orden = paso + 1 then 'activa' else 'bloqueada' end,
           'progreso', case when d.orden <= paso then d.meta
                            when d.orden = paso + 1 then coalesce(e.progreso, 0) else 0 end)
         order by d.orden), '[]'::jsonb)
    into mis from public.evento_misiones_def d;

  return jsonb_build_object(
    'ahora', now(),
    'estado', case when activo then 'activo' else 'proximo' end,
    'id', cal ->> 'id',
    'prueba', (cal ->> 'prueba')::boolean,
    'inicio', ini,
    'fin', fin,
    'misiones', mis,
    'total', total,
    'figuras', tengo,
    'figuras_total', jsonb_array_length(cfg),
    'indice', (cal ->> 'indice')::int,
    'figura_reclamada', coalesce(e.figura_reclamada, false),
    'figura_lista', activo and total > 0 and paso >= total and not coalesce(e.figura_reclamada, false),
    'carta', carta);
end;
$$;

create or replace function public.reclamar_evento_mision()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  cal jsonb;
  eid text;
  e   public.eventos_jugador%rowtype;
  d   public.evento_misiones_def%rowtype;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;
  perform 1 from public.jugadores where id = uid for update;

  cal := public.evento_calendario();
  eid := cal ->> 'id';
  if now() < (cal ->> 'inicio')::timestamptz or now() >= (cal ->> 'fin')::timestamptz then
    raise exception 'El evento no esta activo';
  end if;

  select * into e from public.eventos_jugador where jugador_id = uid and evento = eid for update;
  if not found then
    raise exception 'Aun no completas esta mision';
  end if;

  select * into d from public.evento_misiones_def where orden = e.paso + 1;
  if not found then
    raise exception 'Ya completaste todas las misiones';
  end if;
  if e.progreso < d.meta then
    raise exception 'Aun no completas esta mision';
  end if;

  update public.eventos_jugador set paso = paso + 1, progreso = 0
   where jugador_id = uid and evento = eid;
  perform public.premiar(uid, d.premio);

  return jsonb_build_object('orden', d.orden, 'premio', d.premio);
end;
$$;

-- Reclama la carta de ESTE evento (una sola vez por evento)
create or replace function public.reclamar_figura_evento()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid      uuid := auth.uid();
  cal      jsonb;
  eid      text;
  e        public.eventos_jugador%rowtype;
  total    int;
  cid      int;
  c        public.cartas%rowtype;
  es_nueva boolean;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;
  perform 1 from public.jugadores where id = uid for update;

  cal := public.evento_calendario();
  eid := cal ->> 'id';
  if now() < (cal ->> 'inicio')::timestamptz or now() >= (cal ->> 'fin')::timestamptz then
    raise exception 'El evento no esta activo';
  end if;

  select count(*) into total from public.evento_misiones_def;
  select * into e from public.eventos_jugador where jugador_id = uid and evento = eid for update;
  if not found or e.paso < total then
    raise exception 'Primero completa todas las misiones';
  end if;
  if e.figura_reclamada then
    raise exception 'Ya reclamaste la carta de este evento';
  end if;

  cid := (cal ->> 'carta')::int;
  select * into c from public.cartas where id = cid and activa;
  if not found then
    raise exception 'La carta de este evento aun no esta lista, vuelve mas tarde';
  end if;

  insert into public.inventario (jugador_id, carta_id, cantidad)
  values (uid, c.id, 1)
  on conflict (jugador_id, carta_id)
  do update set cantidad = public.inventario.cantidad + 1
  returning (cantidad = 1) into es_nueva;

  update public.eventos_jugador set figura_reclamada = true, figura_carta = c.id
   where jugador_id = uid and evento = eid;

  return jsonb_build_object(
    'carta', jsonb_build_object('id', c.id, 'nombre', c.nombre, 'rareza', c.rareza,
                                'archivo', c.archivo, 'nueva', es_nueva),
    'premio', null);
end;
$$;

-- 5. PERMISOS ----------------------------------------------------------------------------------
revoke execute on function public.evento_calendario()                    from public, anon, authenticated;
revoke execute on function public.evento_sumar(uuid, text, int)          from public, anon, authenticated;

revoke execute on function public.ver_evento()               from public, anon;
revoke execute on function public.reclamar_evento_mision()   from public, anon;
revoke execute on function public.reclamar_figura_evento()   from public, anon;

grant execute on function public.ver_evento()               to authenticated;
grant execute on function public.reclamar_evento_mision()   to authenticated;
grant execute on function public.reclamar_figura_evento()   to authenticated;

commit;

notify pgrst, 'reload schema';

-- =====================================================================================
-- COMANDOS UTILES (no se ejecutan solos)
--
-- Cambiar la hora del evento (ejemplo: 19:00 a 21:00, hora de Lima):
--   update public.configuracion set valor = '19' where clave = 'evento_hora';
-- Cambiar la duracion (ejemplo: 3 horas):
--   update public.configuracion set valor = '3' where clave = 'evento_horas';
-- Reiniciar el bucle para que HOY salga la primera carta de la lista:
--   update public.configuracion set valor = to_jsonb(to_char(public.hoy_lima(), 'YYYY-MM-DD')) where clave = 'evento_ancla';
-- Ver que carta sale cada dia de los proximos 24 dias:
--   select d::date as dia, (c.valor ->> (((d::date - (a.valor #>> '{}')::date) % 24 + 24) % 24)::int)::int as carta_id
--     from generate_series(public.hoy_lima(), public.hoy_lima() + 23, interval '1 day') d,
--          public.configuracion c, public.configuracion a
--    where c.clave = 'evento_cartas' and a.clave = 'evento_ancla' order by d;
--
-- MODO PRUEBA: ver el evento sin esperar a la hora de inicio.
-- 1) Empezar una prueba (el evento empieza ya y dura 3 horas; la carta es la primera de la lista, o pon "carta": 85):
--
--   insert into public.configuracion (clave, valor)
--   values ('evento_prueba', jsonb_build_object('inicio', now() - interval '1 minute', 'horas', 3))
--   on conflict (clave) do update set valor = excluded.valor;
--
--   (si lo quieres con cuenta atras de 2 minutos: usa  now() + interval '2 minutes'  en lugar de  now() - interval '1 minute')
--
-- 2) Terminar la prueba y dejarlo todo como estaba (corre las 2 lineas):
--
--   delete from public.configuracion  where clave  = 'evento_prueba';
--   delete from public.eventos_jugador where evento = 'prueba';
--   -- opcional: quitarte la carta que ganaste de prueba (cambia TU_ID por tu ID de jugador y 67 por la carta)
--   -- update public.inventario set cantidad = cantidad - 1 where carta_id = 67
--   --   and jugador_id = (select id from public.jugadores where codigo = 'TU_ID');
-- =====================================================================================
