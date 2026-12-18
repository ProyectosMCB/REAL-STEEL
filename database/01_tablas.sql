-- ALBUM ROBOTS - Script 1: tablas, permisos, cuentas y cartas iniciales
-- Pegar completo en Supabase > SQL Editor > Run

-- 1. CATALOGO DE CARTAS ------------------------------------------------
create table public.cartas (
  id      int primary key,                 -- numero de la carta (1..90)
  rareza  text not null check (rareza in
          ('comun','superbot','premium','evento','campeon')),
  nombre  text not null,
  archivo text not null,                   -- nombre exacto del archivo en img/cartas/
  activa  boolean not null default true    -- false = todavia no sale en sobres ni tienda
);

-- 2. JUGADORES ----------------------------------------------------------
create table public.jugadores (
  id        uuid primary key references auth.users(id) on delete cascade,
  nombre    text not null check (char_length(nombre) between 1 and 20),
  codigo    text not null unique,          -- ID para que te agreguen como amigo
  creditos  int  not null default 100 check (creditos >= 0),
  gemas     int  not null default 20  check (gemas >= 0),
  creado_en timestamptz not null default now()
);

-- 3. INVENTARIO (cuantas copias de cada carta tiene cada jugador) ------
create table public.inventario (
  jugador_id uuid not null references public.jugadores(id) on delete cascade,
  carta_id   int  not null references public.cartas(id),
  cantidad   int  not null default 1 check (cantidad >= 0),
  pegada     boolean not null default false,   -- ya esta pegada en el album
  primary key (jugador_id, carta_id)
);

-- 4. CONFIGURACION (precios y probabilidades, editables sin tocar codigo)
create table public.configuracion (
  clave text primary key,
  valor jsonb not null
);

-- 5. SEGURIDAD (RLS) ----------------------------------------------------
alter table public.cartas        enable row level security;
alter table public.jugadores     enable row level security;
alter table public.inventario    enable row level security;
alter table public.configuracion enable row level security;

create policy "ver cartas" on public.cartas
  for select to anon, authenticated using (true);

create policy "ver configuracion" on public.configuracion
  for select to authenticated using (true);

create policy "ver mi perfil" on public.jugadores
  for select to authenticated using (id = (select auth.uid()));

create policy "cambiar mi nombre" on public.jugadores
  for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy "ver mi inventario" on public.inventario
  for select to authenticated using (jugador_id = (select auth.uid()));

-- 6. PERMISOS (no se exponen tablas automaticamente, se da lo minimo) ---
grant select on public.cartas        to anon, authenticated;
grant select on public.configuracion to authenticated;
grant select on public.jugadores     to authenticated;
grant update (nombre) on public.jugadores to authenticated;   -- saldo NO se puede editar desde la pagina
grant select on public.inventario    to authenticated;        -- el inventario solo cambia via funciones

-- 7. CARTAS --------------------------------------------------------------
-- Las 90 cartas de robots se crean en el script 09 (se ejecuta despues del 07).
-- 'archivo' debe ser IDENTICO al nombre del archivo en img/cartas/ (mayusculas incluidas).

-- 8. CONFIGURACION INICIAL ----------------------------------------------
insert into public.configuracion (clave, valor) values
  -- Sobres: casi siempre salen COMUNES; SuperBot y Premium son raros. Evento y Campeon NO salen en sobres.
  ('probabilidades_sobre',
   '{"comun":96,"superbot":3,"premium":1}'),
  ('recurso_valores',   '{"valores":[10,20,30,50,100,200],"pesos":[55,25,12,5,2.5,0.5]}'),
  ('precio_tienda',
   '{"comun":20,"superbot":80,"premium":250}'),
  ('sobres_gratis_dia', '3'),
  ('precio_sobre',      '{"creditos":300,"gemas":60}');

-- 9. CREAR PERFIL AUTOMATICAMENTE AL REGISTRARSE -------------------------
create or replace function public.crear_jugador()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  c text;
begin
  loop
    c := upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6));
    exit when not exists (select 1 from public.jugadores where codigo = c);
  end loop;

  insert into public.jugadores (id, nombre, codigo)
  values (new.id,
          left(coalesce(nullif(new.raw_user_meta_data->>'nombre', ''), 'Jugador'), 20),
          c);

  -- regalo inicial: la carta #1 (una comun)
  insert into public.inventario (jugador_id, carta_id, cantidad) values (new.id, 1, 1);
  return new;
end;
$$;

revoke execute on function public.crear_jugador() from public, anon, authenticated;

create trigger al_crear_usuario
  after insert on auth.users
  for each row execute function public.crear_jugador();
