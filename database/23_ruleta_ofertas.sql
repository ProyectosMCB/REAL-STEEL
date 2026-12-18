-- ALBUM ROBOTS - Script 23: RULETA (1 giro por hora) y OFERTAS RELAMPAGO (mitad de precio por 1 hora)
-- Pegar completo en Supabase > SQL Editor > Run. Se puede ejecutar de nuevo sin romper nada.
--
-- RULETA
--   * Cada jugador puede girar 1 vez cada 60 minutos (desde su ultimo giro).
--   * 8 premios, el premio se elige en el SERVIDOR (la pagina solo anima la ruleta).
--   * Premios: monedas, creditos, sobres (se guardan en "sobres guardados") y 2 premios grandes combinados.
-- OFERTAS
--   * Cada hora, el servidor tira un dado por separado para CARTAS, SOBRES y PAQUETES.
--     Puede salir oferta en ninguno, en uno, en dos o en los tres.
--   * Es igual para todos los jugadores. Dura la hora completa (hora en punto a hora en punto).
--   * El descuento se aplica dentro de las funciones de compra, asi que no se puede falsificar desde la pagina.

begin;

-- 1. COLUMNA NUEVA --------------------------------------------------------------
alter table public.jugadores add column if not exists ultima_ruleta timestamptz;

-- 2. CONFIGURACION (editable sin tocar codigo) ------------------------------------
-- Cada premio: monedas / creditos / sobres (los que no pongas valen 0) y "peso" (probabilidad relativa).
-- El ORDEN de la lista es el orden de los casilleros en la ruleta. Siempre deben ser 8 premios.
insert into public.configuracion (clave, valor) values
  ('ruleta', '{
     "cooldown_min": 60,
     "premios": [
       {"monedas": 30,                   "peso": 30},
       {"creditos": 2,                   "peso": 12},
       {"monedas": 60,                   "peso": 26},
       {"sobres": 1,                     "peso": 4},
       {"monedas": 100,                  "peso": 17},
       {"creditos": 5,                   "peso": 8},
       {"monedas": 150, "sobres": 1,     "peso": 1.5, "grande": true},
       {"monedas": 200, "creditos": 10,  "peso": 1.5, "grande": true}
     ]}'),
  -- probabilidad (en %) de que salga oferta cada hora en cada seccion, y descuento (en %)
  ('ofertas', '{"prob_cartas": 25, "prob_sobres": 25, "prob_paquetes": 25, "descuento": 50}')
on conflict (clave) do nothing;   -- si ya existen, no te pisa tus cambios

-- 3. OFERTAS: tabla y funciones ---------------------------------------------------
create table if not exists public.ofertas_hora (
  hora      timestamptz primary key,
  cartas    boolean not null default false,
  sobres    boolean not null default false,
  paquetes  boolean not null default false,
  descuento int     not null default 50 check (descuento between 1 and 90)
);
alter table public.ofertas_hora enable row level security;   -- sin politicas: solo se usa desde las funciones

-- Oferta de la hora actual (la crea la primera vez que alguien la pide; todos ven la misma)
create or replace function public.oferta_actual()
returns public.ofertas_hora
language plpgsql
security definer
set search_path = ''
as $$
declare
  h   timestamptz := date_trunc('hour', now());
  o   public.ofertas_hora;
  cfg jsonb;
begin
  select * into o from public.ofertas_hora where hora = h;
  if not found then
    select valor into cfg from public.configuracion where clave = 'ofertas';
    insert into public.ofertas_hora (hora, cartas, sobres, paquetes, descuento)
    values (
      h,
      random() * 100 < coalesce((cfg ->> 'prob_cartas')::numeric,   0),
      random() * 100 < coalesce((cfg ->> 'prob_sobres')::numeric,   0),
      random() * 100 < coalesce((cfg ->> 'prob_paquetes')::numeric, 0),
      coalesce((cfg ->> 'descuento')::int, 50)
    )
    on conflict (hora) do nothing;
    select * into o from public.ofertas_hora where hora = h;
    delete from public.ofertas_hora where hora < h - interval '2 days';
  end if;
  return o;
end;
$$;

-- Precio final de algo segun la oferta de esta hora. p_tipo: 'cartas' | 'sobres' | 'paquetes'
create or replace function public.precio_con_oferta(p_tipo text, p_precio int)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  o public.ofertas_hora := public.oferta_actual();
begin
  if p_precio is null then
    return null;
  end if;
  if (p_tipo = 'cartas'   and o.cartas)
  or (p_tipo = 'sobres'   and o.sobres)
  or (p_tipo = 'paquetes' and o.paquetes) then
    return greatest(1, ceil(p_precio * (100 - o.descuento) / 100.0)::int);
  end if;
  return p_precio;
end;
$$;

-- Lo que ve la pagina: que ofertas hay ahora y cuando terminan
create or replace function public.ver_ofertas()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  o public.ofertas_hora;
begin
  if auth.uid() is null then
    raise exception 'Debes iniciar sesion';
  end if;
  o := public.oferta_actual();
  return jsonb_build_object(
    'hora', o.hora,
    'siguiente', o.hora + interval '1 hour',
    'descuento', o.descuento,
    'cartas', o.cartas,
    'sobres', o.sobres,
    'paquetes', o.paquetes,
    'ahora', now());
end;
$$;

-- 4. TIENDA CON OFERTAS (mismas funciones de antes + el descuento) ---------------------
-- Cartas de la hora: muestra precio final y precio normal
create or replace function public.ver_tienda()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid     uuid := auth.uid();
  h       timestamptz := date_trunc('hour', now());
  secs    jsonb;
  precios jsonb;
  nombres text[] := array['baja', 'media', 'alta'];
  s       int;
  rz      text;
  cid     int;
  salida  jsonb := '[]'::jsonb;
  f       record;
  o       public.ofertas_hora;
  base    int;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;

  perform 1 from public.jugadores where id = uid for update;
  if not found then
    raise exception 'Jugador no encontrado';
  end if;

  if not exists (select 1 from public.tienda_jugador where jugador_id = uid and hora = h) then
    delete from public.tienda_jugador where jugador_id = uid and hora < h;
    select valor into secs from public.configuracion where clave = 'tienda_secciones';
    for s in 1 .. 3 loop
      rz := public.elegir_rareza_de(secs -> nombres[s]);
      cid := null;
      if rz is not null then
        select id into cid from public.cartas where rareza = rz and activa order by random() limit 1;
      end if;
      insert into public.tienda_jugador (jugador_id, hora, slot, carta_id) values (uid, h, s, cid);
    end loop;
  end if;

  select valor into precios from public.configuracion where clave = 'precio_tienda';
  o := public.oferta_actual();

  for f in
    select t.slot, t.comprada, c.id, c.nombre, c.rareza, c.archivo
    from public.tienda_jugador t
    left join public.cartas c on c.id = t.carta_id
    where t.jugador_id = uid and t.hora = h
    order by t.slot
  loop
    base := case when f.id is null then null else (precios ->> f.rareza)::int end;
    salida := salida || jsonb_build_array(jsonb_build_object(
      'slot', f.slot,
      'seccion', nombres[f.slot],
      'comprada', f.comprada,
      'precio', public.precio_con_oferta('cartas', base),
      'precio_normal', base,
      'carta', case when f.id is null then null else jsonb_build_object(
                 'id', f.id, 'nombre', f.nombre, 'rareza', f.rareza, 'archivo', f.archivo) end));
  end loop;

  return jsonb_build_object('hora', h, 'siguiente', h + interval '1 hour', 'ofertas', salida,
                            'oferta', o.cartas, 'descuento', o.descuento);
end;
$$;

-- Comprar carta de la tienda (con creditos)
create or replace function public.comprar_carta(p_slot int)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid      uuid := auth.uid();
  h        timestamptz := date_trunc('hour', now());
  j        public.jugadores%rowtype;
  t        public.tienda_jugador%rowtype;
  c        public.cartas%rowtype;
  precio   int;
  es_nueva boolean;
  s_cred   int;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;

  select * into j from public.jugadores where id = uid for update;
  if not found then
    raise exception 'Jugador no encontrado';
  end if;

  select * into t from public.tienda_jugador where jugador_id = uid and hora = h and slot = p_slot;
  if not found or t.carta_id is null then
    raise exception 'Esa carta no esta disponible';
  end if;
  if t.comprada then
    raise exception 'Ya compraste esa carta en esta hora';
  end if;

  select * into c from public.cartas where id = t.carta_id;
  select (valor ->> c.rareza)::int into precio from public.configuracion where clave = 'precio_tienda';
  if precio is null then
    raise exception 'Esta carta no tiene precio';
  end if;
  precio := public.precio_con_oferta('cartas', precio);      -- <- oferta
  if j.creditos < precio then
    raise exception 'No tienes suficientes creditos';
  end if;

  update public.jugadores set creditos = creditos - precio where id = uid returning creditos into s_cred;
  update public.tienda_jugador set comprada = true
   where jugador_id = uid and hora = h and slot = p_slot;

  insert into public.inventario (jugador_id, carta_id, cantidad)
  values (uid, c.id, 1)
  on conflict (jugador_id, carta_id)
  do update set cantidad = public.inventario.cantidad + 1
  returning (cantidad = 1) into es_nueva;

  perform public.registrar_evento(uid, 'carta_comprada', 1);

  return jsonb_build_object(
    'carta', jsonb_build_object('id', c.id, 'nombre', c.nombre, 'rareza', c.rareza,
                                'archivo', c.archivo, 'nueva', es_nueva),
    'precio', precio,
    'saldo_creditos', s_cred);
end;
$$;

-- Abrir sobre (gratis / monedas / guardado). Con oferta, el sobre de monedas cuesta menos.
create or replace function public.abrir_sobre(p_pago text default 'gratis')
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid        uuid := auth.uid();
  j          public.jugadores%rowtype;
  hoy        date := public.hoy_lima();
  precio     int;
  gratis_max int;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;

  select * into j from public.jugadores where id = uid for update;
  if not found then
    raise exception 'Jugador no encontrado';
  end if;

  select (valor #>> '{}')::int into gratis_max from public.configuracion where clave = 'sobres_gratis_dia';
  select (valor ->> 'monedas')::int into precio from public.configuracion where clave = 'precio_sobre';
  precio := public.precio_con_oferta('sobres', precio);      -- <- oferta

  if p_pago = 'gratis' then
    if j.dia_sobres is distinct from hoy then
      j.sobres_usados := 0;
    end if;
    if j.sobres_usados >= gratis_max then
      raise exception 'Ya abriste tus sobres gratis de hoy';
    end if;
    update public.jugadores set dia_sobres = hoy, sobres_usados = j.sobres_usados + 1 where id = uid;

  elsif p_pago = 'monedas' then
    if j.monedas < precio then
      raise exception 'No tienes suficientes monedas';
    end if;
    update public.jugadores set monedas = monedas - precio where id = uid;

  elsif p_pago = 'guardado' then
    if j.sobres_extra < 1 then
      raise exception 'No tienes sobres guardados';
    end if;
    update public.jugadores set sobres_extra = sobres_extra - 1 where id = uid;

  else
    raise exception 'Forma de pago no valida';
  end if;

  return public.abrir_n(uid, 1);
end;
$$;

-- Lote de 5 o 10 sobres (monedas)
create or replace function public.comprar_lote(p_n int)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid    uuid := auth.uid();
  j      public.jugadores%rowtype;
  lote   jsonb;
  precio int;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;
  select * into j from public.jugadores where id = uid for update;

  select x into lote from public.configuracion c, jsonb_array_elements(c.valor) x
   where c.clave = 'lotes_sobre' and (x ->> 'n')::int = p_n;
  if lote is null then
    raise exception 'Ese lote no existe';
  end if;
  precio := public.precio_con_oferta('sobres', (lote ->> 'monedas')::int);   -- <- oferta
  if j.monedas < precio then
    raise exception 'No tienes suficientes monedas';
  end if;

  update public.jugadores set monedas = monedas - precio where id = uid;
  return public.abrir_n(uid, p_n);
end;
$$;

-- Paquete de monedas (pagas creditos). Con oferta cuesta menos creditos y recibes lo mismo.
create or replace function public.comprar_paquete(p_id text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid   uuid := auth.uid();
  j     public.jugadores%rowtype;
  p     jsonb;
  res   jsonb;
  n     int;
  costo int;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;
  select * into j from public.jugadores where id = uid for update;

  select x into p from public.configuracion c, jsonb_array_elements(c.valor) x
   where c.clave = 'paquetes' and x ->> 'id' = p_id;
  if p is null then
    raise exception 'Ese paquete no existe';
  end if;
  costo := public.precio_con_oferta('paquetes', (p ->> 'creditos')::int);    -- <- oferta
  if j.creditos < costo then
    raise exception 'No tienes suficientes creditos';
  end if;

  update public.jugadores
     set creditos = creditos - costo, monedas = monedas + (p ->> 'monedas')::int
   where id = uid;
  perform public.registrar_evento(uid, 'paquete_comprado', 1);

  n := coalesce((p ->> 'sobres')::int, 0);
  if n > 0 then
    res := public.abrir_n(uid, n);
  else
    res := jsonb_build_object('cartas', '[]'::jsonb, 'creditos', 0, 'monedas', 0);
  end if;
  return res || jsonb_build_object('monedas_paquete', (p ->> 'monedas')::int);
end;
$$;

-- 5. RULETA: funciones -----------------------------------------------------------------
-- Estado de la ruleta: casilleros (sin probabilidades) y cuando se puede volver a girar
create or replace function public.ver_ruleta()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid      uuid := auth.uid();
  j        public.jugadores%rowtype;
  cfg      jsonb;
  cd       interval;
  proximo  timestamptz;
  casillas jsonb := '[]'::jsonb;
  x        jsonb;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;
  select * into j from public.jugadores where id = uid;
  if not found then
    raise exception 'Jugador no encontrado';
  end if;

  select valor into cfg from public.configuracion where clave = 'ruleta';
  cd := make_interval(mins => coalesce((cfg ->> 'cooldown_min')::int, 60));

  for x in select e.value from jsonb_array_elements(cfg -> 'premios') e loop
    casillas := casillas || jsonb_build_array(jsonb_build_object(
      'monedas',  coalesce((x ->> 'monedas')::int, 0),
      'creditos', coalesce((x ->> 'creditos')::int, 0),
      'sobres',   coalesce((x ->> 'sobres')::int, 0),
      'grande',   coalesce((x ->> 'grande')::boolean, false)));
  end loop;

  if j.ultima_ruleta is not null and now() < j.ultima_ruleta + cd then
    proximo := j.ultima_ruleta + cd;
  end if;

  return jsonb_build_object('premios', casillas, 'proximo', proximo, 'ahora', now());
end;
$$;

-- Girar la ruleta (1 vez por hora). Elige el premio, lo entrega y devuelve en que casillero cae.
create or replace function public.girar_ruleta()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid      uuid := auth.uid();
  j        public.jugadores%rowtype;
  cfg      jsonb;
  premios  jsonb;
  n        int;
  cd       interval;
  tot      numeric;
  roll     numeric;
  acc      numeric := 0;
  i        int;
  idx      int;
  p        jsonb;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;

  select * into j from public.jugadores where id = uid for update;   -- bloquea: no se puede girar 2 veces a la vez
  if not found then
    raise exception 'Jugador no encontrado';
  end if;

  select valor into cfg from public.configuracion where clave = 'ruleta';
  premios := cfg -> 'premios';
  n := coalesce(jsonb_array_length(premios), 0);
  if n < 1 then
    raise exception 'La ruleta no esta configurada';
  end if;
  cd := make_interval(mins => coalesce((cfg ->> 'cooldown_min')::int, 60));

  if j.ultima_ruleta is not null and now() < j.ultima_ruleta + cd then
    raise exception 'Todavia no puedes girar la ruleta';
  end if;

  select sum(coalesce((x ->> 'peso')::numeric, 0)) into tot from jsonb_array_elements(premios) x;
  if tot is null or tot <= 0 then
    raise exception 'La ruleta no esta configurada';
  end if;

  roll := random() * tot;
  idx := n - 1;
  for i in 0 .. n - 1 loop
    acc := acc + coalesce((premios -> i ->> 'peso')::numeric, 0);
    if roll < acc then
      idx := i;
      exit;
    end if;
  end loop;

  p := premios -> idx;
  perform public.premiar(uid, p);                                    -- suma monedas, creditos y sobres guardados
  update public.jugadores set ultima_ruleta = now() where id = uid;

  return jsonb_build_object(
    'indice', idx,
    'premio', jsonb_build_object(
      'monedas',  coalesce((p ->> 'monedas')::int, 0),
      'creditos', coalesce((p ->> 'creditos')::int, 0),
      'sobres',   coalesce((p ->> 'sobres')::int, 0)),
    'proximo', now() + cd,
    'ahora', now());
end;
$$;

-- 6. PERMISOS ------------------------------------------------------------------------
revoke execute on function public.oferta_actual()                 from public, anon, authenticated;
revoke execute on function public.precio_con_oferta(text, int)    from public, anon, authenticated;

revoke execute on function public.ver_ofertas()    from public, anon;
revoke execute on function public.ver_ruleta()     from public, anon;
revoke execute on function public.girar_ruleta()   from public, anon;
grant  execute on function public.ver_ofertas()    to authenticated;
grant  execute on function public.ver_ruleta()     to authenticated;
grant  execute on function public.girar_ruleta()   to authenticated;

grant execute on function public.ver_tienda()           to authenticated;
grant execute on function public.comprar_carta(int)     to authenticated;
grant execute on function public.abrir_sobre(text)      to authenticated;
grant execute on function public.comprar_lote(int)      to authenticated;
grant execute on function public.comprar_paquete(text)  to authenticated;

commit;

notify pgrst, 'reload schema';

-- ============================================================================================
-- COMANDOS UTILES (copiar y pegar uno solo cuando quieras)
-- ============================================================================================
-- Cambiar la probabilidad de oferta (en %) y el descuento:
--   update public.configuracion set valor = '{"prob_cartas":30,"prob_sobres":20,"prob_paquetes":15,"descuento":50}' where clave = 'ofertas';
-- Forzar una oferta AHORA en las 3 secciones (por ejemplo para probar). Dura hasta que termine esta hora:
--   insert into public.ofertas_hora (hora, cartas, sobres, paquetes, descuento)
--   values (date_trunc('hour', now()), true, true, true, 50)
--   on conflict (hora) do update set cartas = true, sobres = true, paquetes = true;
-- Quitar las ofertas de esta hora:
--   update public.ofertas_hora set cartas = false, sobres = false, paquetes = false where hora = date_trunc('hour', now());
-- Cambiar cada cuantos minutos se puede girar (ejemplo 30):
--   update public.configuracion set valor = jsonb_set(valor, '{cooldown_min}', '30') where clave = 'ruleta';
-- Poder girar ya mismo (para probar), solo tu cuenta, cambia el nombre:
--   update public.jugadores set ultima_ruleta = null where nombre = 'TuNombre';
