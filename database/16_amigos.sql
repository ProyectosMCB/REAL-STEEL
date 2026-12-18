-- ALBUM ROBOTS - Script 16: AMIGOS (todos los que quieras) + apodo + chat privado con cada amigo
-- Pegar completo en Supabase > SQL Editor > Run (una sola vez, despues del script 15).
--
-- Que hace:
--   * Puedes agregar a TODOS los amigos que quieras (con su ID de 6 letras). Las solicitudes, aceptar, rechazar,
--     quitar amigos e intercambiar ya funcionan para varios amigos desde los scripts 4 y 7: aqui no se limita nada.
--   * Apodo: cada uno elige como llama a cada amigo (solo lo ve quien lo pone).
--   * Chat privado con cada amigo (maximo 500 caracteres por mensaje; se guardan los ultimos 500 mensajes de cada chat).
--   * Con cualquier amigo puedes chatear, intercambiar cartas y jugar duelos (script 17).

begin;

alter table public.amistades add column if not exists apodo_de   text check (char_length(apodo_de)   <= 20);
alter table public.amistades add column if not exists apodo_para text check (char_length(apodo_para) <= 20);

create table if not exists public.mensajes (
  id          bigint generated always as identity primary key,
  amistad_id  bigint not null references public.amistades(id) on delete cascade,
  de          uuid   not null references public.jugadores(id) on delete cascade,
  texto       text   not null check (char_length(texto) between 1 and 500),
  creado_en   timestamptz not null default now(),
  leido_en    timestamptz
);
create index if not exists mensajes_chat on public.mensajes (amistad_id, id);
alter table public.mensajes enable row level security;     -- sin politicas: solo las funciones de abajo

-- 1. PANTALLA "AMIGOS" ---------------------------------------------------------------------------
-- Misma forma que antes (amigos / recibidas / enviadas) + apodo y mensajes sin leer de cada amigo.
create or replace function public.ver_amigos()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;
  return jsonb_build_object(
    'amigos', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', a.id, 'jugador', j.id, 'nombre', j.nombre, 'codigo', j.codigo,
               'apodo',     case when a.de = uid then a.apodo_de   else a.apodo_para end,
               'me_dice',   case when a.de = uid then a.apodo_para else a.apodo_de   end,
               'sin_leer',  (select count(*) from public.mensajes m
                              where m.amistad_id = a.id and m.de <> uid and m.leido_en is null))
               order by lower(coalesce(case when a.de = uid then a.apodo_de else a.apodo_para end, j.nombre)))
      from public.amistades a
      join public.jugadores j on j.id = case when a.de = uid then a.para else a.de end
      where a.estado = 'aceptada' and (a.de = uid or a.para = uid)), '[]'::jsonb),
    'recibidas', coalesce((
      select jsonb_agg(jsonb_build_object('id', a.id, 'nombre', j.nombre, 'codigo', j.codigo)
                       order by a.creado_en)
      from public.amistades a join public.jugadores j on j.id = a.de
      where a.estado = 'pendiente' and a.para = uid), '[]'::jsonb),
    'enviadas', coalesce((
      select jsonb_agg(jsonb_build_object('id', a.id, 'nombre', j.nombre, 'codigo', j.codigo)
                       order by a.creado_en)
      from public.amistades a join public.jugadores j on j.id = a.para
      where a.estado = 'pendiente' and a.de = uid), '[]'::jsonb)
  );
end;
$$;

-- Apodo con el que TU llamas a un amigo (p_amistad = id de la amistad; vacio = quitar apodo)
create or replace function public.poner_apodo(p_amistad bigint, p_apodo text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  ap  text := nullif(btrim(coalesce(p_apodo, '')), '');
  n   int;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;
  if ap is not null and char_length(ap) > 20 then
    raise exception 'El apodo puede tener maximo 20 letras';
  end if;
  update public.amistades
     set apodo_de   = case when de   = uid then ap else apodo_de   end,
         apodo_para = case when para = uid then ap else apodo_para end
   where id = p_amistad and estado = 'aceptada' and (de = uid or para = uid);
  get diagnostics n = row_count;
  if n = 0 then
    raise exception 'Esa persona no es tu amigo';
  end if;
  return ap;
end;
$$;

-- 2. CHAT ---------------------------------------------------------------------------------------------
create or replace function public.enviar_mensaje(p_amistad bigint, p_texto text)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  a   public.amistades%rowtype;
  t   text := btrim(coalesce(p_texto, ''));
  mid bigint;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;
  if t = '' then
    raise exception 'Escribe un mensaje';
  end if;
  if char_length(t) > 500 then
    raise exception 'El mensaje es muy largo (maximo 500 letras)';
  end if;
  select * into a from public.amistades
   where id = p_amistad and estado = 'aceptada' and (de = uid or para = uid);
  if not found then
    raise exception 'Esa persona no es tu amigo';
  end if;

  insert into public.mensajes (amistad_id, de, texto) values (a.id, uid, t) returning id into mid;

  -- se guardan solo los ultimos 500 mensajes de ese chat
  delete from public.mensajes
   where amistad_id = a.id
     and id < (select id from public.mensajes where amistad_id = a.id order by id desc offset 499 limit 1);
  return mid;
end;
$$;

-- Devuelve los mensajes con id mayor a p_desde (0 = los ultimos 100) y marca como leidos los que recibiste
create or replace function public.ver_chat(p_amistad bigint, p_desde bigint default 0)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid  uuid := auth.uid();
  a    public.amistades%rowtype;
  msgs jsonb;
  vistos bigint;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;
  select * into a from public.amistades
   where id = p_amistad and estado = 'aceptada' and (de = uid or para = uid);
  if not found then
    return jsonb_build_object('mensajes', '[]'::jsonb, 'leido_hasta', 0);
  end if;

  update public.mensajes set leido_en = now()
   where amistad_id = a.id and de <> uid and leido_en is null;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', x.id, 'mio', x.de = uid, 'texto', x.texto, 'creado_en', x.creado_en) order by x.id), '[]'::jsonb)
    into msgs
    from (select * from public.mensajes
           where amistad_id = a.id
             and (case when p_desde > 0 then id > p_desde else true end)
           order by id desc
           limit case when p_desde > 0 then 200 else 100 end) x;

  select coalesce(max(id), 0) into vistos from public.mensajes
   where amistad_id = a.id and de = uid and leido_en is not null;

  return jsonb_build_object('mensajes', msgs, 'leido_hasta', vistos);
end;
$$;

-- 3. PERMISOS ------------------------------------------------------------------------------------------
revoke execute on function public.poner_apodo(bigint, text)           from public, anon;
revoke execute on function public.enviar_mensaje(bigint, text)        from public, anon;
revoke execute on function public.ver_chat(bigint, bigint)            from public, anon;
grant  execute on function public.poner_apodo(bigint, text)           to authenticated;
grant  execute on function public.enviar_mensaje(bigint, text)        to authenticated;
grant  execute on function public.ver_chat(bigint, bigint)            to authenticated;

commit;

notify pgrst, 'reload schema';
