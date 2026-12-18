-- ALBUM ROBOTS - Script 20: BATALLA NAVAL (4.o juego de duelos) y arreglo visual de la Memoria
-- Pegar completo en Supabase > SQL Editor > Run (una sola vez, despues del script 17). Se puede repetir sin romper nada.
--
-- Batalla naval: tablero de 7x7, cada jugador coloca 4 barcos (de 4, 3, 3 y 2 casillas) EN SECRETO y a la vez.
-- Despues se turnan para disparar a una casilla del mar del otro: agua, tocado o hundido. Gana quien hunda toda la flota.
-- Tiempo para colocar la flota: 4 minutos (si solo uno coloca, gana ese; si nadie coloca, empate y se devuelve todo).
-- Cada disparo dura 3 minutos como los demas duelos. La flota de cada uno solo la ve su dueno hasta que termina la partida.
-- La apuesta funciona igual que en los otros juegos (el ganador se lleva el pozo).

begin;

update public.configuracion
   set valor = valor || jsonb_build_object('colocar_seg', 240)
 where clave = 'duelos' and not (valor ? 'colocar_seg');

alter table public.duelos drop constraint if exists duelos_tipo_check;
alter table public.duelos add constraint duelos_tipo_check check (tipo in ('conecta4', 'memoria', 'dados', 'naval'));

-- El duelo tal como lo ve un jugador: ahora incluye TU flota y, solo cuando ya termino, la flota del rival
create or replace function public.duelo_json(d public.duelos, uid uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  soy_a boolean := (d.a = uid);
  rival text;
begin
  select nombre into rival from public.jugadores where id = case when soy_a then d.b else d.a end;
  return jsonb_build_object(
    'id', d.id, 'tipo', d.tipo, 'estado', d.estado,
    'yo', case when soy_a then 1 else 2 end,
    'soy_retador', soy_a,
    'rival', rival,
    'apuesta_monedas', d.apuesta_monedas, 'apuesta_creditos', d.apuesta_creditos,
    'turno_mio', (d.estado = 'jugando' and d.turno = uid),
    'turno_vence', d.turno_vence,
    'ganador_yo', case when d.ganador is null then null else (d.ganador = uid) end,
    'motivo', d.motivo,
    'pub', d.pub,
    'mio', case when d.tipo = 'naval' then d.sec -> (case when soy_a then 'fa' else 'fb' end) else null end,
    'rival_flota', case when d.tipo = 'naval' and d.estado = 'terminado'
                        then d.sec -> (case when soy_a then 'fb' else 'fa' end) else null end,
    'version', d.version);
end;
$$;

create or replace function public.duelos_limpiar(uid uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  d   public.duelos%rowtype;
  cfg jsonb;
  inv int;
begin
  select valor into cfg from public.configuracion where clave = 'duelos';
  inv := coalesce((cfg ->> 'invitacion_min')::int, 30);

  for d in select * from public.duelos
            where (a = uid or b = uid) and estado in ('pendiente', 'jugando')
            for update
  loop
    if d.estado = 'pendiente' and d.creado_en < now() - make_interval(mins => inv) then
      perform public.premiar(d.a, jsonb_build_object('monedas', d.apuesta_monedas, 'creditos', d.apuesta_creditos));
      update public.duelos
         set estado = 'cancelado', motivo = 'vencida', visto_b = true, version = version + 1
       where id = d.id;
    elsif d.estado = 'jugando' and d.turno_vence is not null and d.turno_vence < now() then
      if d.turno is null then
        -- se acabo el tiempo de colocar la flota: pierde quien no la coloco (si nadie la coloco, empate)
        perform public.duelo_terminar(d.id,
          case when (d.pub -> 'listo' ->> 0)::boolean and not (d.pub -> 'listo' ->> 1)::boolean then d.a
               when (d.pub -> 'listo' ->> 1)::boolean and not (d.pub -> 'listo' ->> 0)::boolean then d.b
               else null end, 'tiempo');
      else
        perform public.duelo_terminar(d.id, case when d.turno = d.a then d.b else d.a end, 'tiempo');
      end if;
    end if;
  end loop;
end;
$$;

-- BATALLA NAVAL. Fase 'colocar': p_datos = [{"r":fila,"c":columna,"h":horizontal,"n":largo} x4].
-- Fase 'batalla': p_a = casilla (0-48, fila*7+columna) a la que disparas.
create or replace function public.duelo_mover_naval(d public.duelos, uid uuid, p_a int, p_datos jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  me     int := case when d.a = uid then 1 else 2 end;
  otro   uuid := case when d.a = uid then d.b else d.a end;
  fase   text := d.pub ->> 'fase';
  grid   int[];
  largos int[] := '{}'::int[];
  k int; i int; n int; r int; c int; sid int;
  h boolean;
  l1 boolean; l2 boolean;
  prim uuid;
  nsec jsonb;
  tira int[];
  obj  int[];
  flota int[];
  ta int[]; tb int[];
  res  int;
  fin  boolean;
begin
  if fase = 'colocar' then
    if (d.pub -> 'listo' ->> (me - 1))::boolean then
      raise exception 'Ya colocaste tu flota';
    end if;
    if p_datos is null or jsonb_typeof(p_datos) <> 'array' or jsonb_array_length(p_datos) <> 4 then
      raise exception 'La flota no es valida';
    end if;

    grid := array_fill(0, array[49]);
    for k in 0 .. 3 loop
      n := (p_datos -> k ->> 'n')::int;
      r := (p_datos -> k ->> 'r')::int;
      c := (p_datos -> k ->> 'c')::int;
      h := (p_datos -> k ->> 'h')::boolean;
      if n is null or r is null or c is null or h is null or n not in (2, 3, 4) then
        raise exception 'La flota no es valida';
      end if;
      largos := largos || n;
      if r < 0 or c < 0 or r > 6 or c > 6 or (h and c + n > 7) or (not h and r + n > 7) then
        raise exception 'Un barco se sale del tablero';
      end if;
      for i in 0 .. n - 1 loop
        sid := (case when h then r * 7 + c + i else (r + i) * 7 + c end) + 1;
        if grid[sid] <> 0 then
          raise exception 'Dos barcos se tocan en la misma casilla';
        end if;
        grid[sid] := k + 1;
      end loop;
    end loop;
    if (select array_agg(x order by x) from unnest(largos) x) <> '{2,3,3,4}'::int[] then
      raise exception 'La flota debe tener barcos de 4, 3, 3 y 2 casillas';
    end if;

    l1 := (d.pub -> 'listo' ->> 0)::boolean;
    l2 := (d.pub -> 'listo' ->> 1)::boolean;
    if me = 1 then l1 := true; else l2 := true; end if;
    nsec := jsonb_set(d.sec, case when me = 1 then '{fa}' else '{fb}' end::text[], to_jsonb(grid));

    if l1 and l2 then
      prim := case when random() < 0.5 then d.a else d.b end;
      return jsonb_build_object(
        'pub', jsonb_set(jsonb_set(d.pub, '{fase}', '"batalla"'), '{listo}', jsonb_build_array(l1, l2)),
        'sec', nsec, 'turno', prim, 'fin', false, 'ganador', null);
    end if;
    return jsonb_build_object(
      'pub', jsonb_set(d.pub, '{listo}', jsonb_build_array(l1, l2)),
      'sec', nsec, 'turno', null::uuid, 'mantener', true, 'fin', false, 'ganador', null);
  end if;

  -- batalla
  if p_a is null or p_a < 0 or p_a > 48 then
    raise exception 'Casilla no valida';
  end if;
  ta := public.jsonb_a_int(d.pub -> 'tiros_a');
  tb := public.jsonb_a_int(d.pub -> 'tiros_b');
  flota := public.jsonb_a_int(d.pub -> 'flota');
  tira := case when me = 1 then ta else tb end;
  obj  := public.jsonb_a_int(d.sec -> case when me = 1 then 'fb' else 'fa' end);
  if tira[p_a + 1] <> 0 then
    raise exception 'Ya disparaste en esa casilla';
  end if;

  if obj[p_a + 1] = 0 then
    tira[p_a + 1] := 1;               -- agua
    res := 1;
  else
    tira[p_a + 1] := 2;               -- tocado
    res := 2;
    sid := obj[p_a + 1];
    if not exists (select 1 from generate_series(1, 49) g where obj[g] = sid and tira[g] < 2) then
      for i in 1 .. 49 loop           -- hundido: se marcan todas las casillas del barco
        if obj[i] = sid then tira[i] := 3; end if;
      end loop;
      res := 3;
      flota[3 - me] := flota[3 - me] - 1;
    end if;
  end if;

  if me = 1 then ta := tira; else tb := tira; end if;
  fin := not exists (select 1 from generate_series(1, 49) g where obj[g] > 0 and tira[g] < 2);

  return jsonb_build_object(
    'pub', jsonb_build_object('fase', 'batalla', 'listo', d.pub -> 'listo',
                              'tiros_a', to_jsonb(ta), 'tiros_b', to_jsonb(tb), 'flota', to_jsonb(flota),
                              'ult', p_a, 'ult_res', res, 'ult_quien', me),
    'turno', otro, 'fin', fin,
    'ganador', case when fin then to_jsonb(uid) else null end);
end;
$$;

-- mover_duelo ahora acepta datos extra (la flota). Se reemplaza la version vieja.
drop function if exists public.mover_duelo(bigint, int);

create or replace function public.retar_duelo(p_rival uuid, p_tipo text, p_monedas int, p_creditos int)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid  uuid := auth.uid();
  cfg  jsonb;
  otro uuid := p_rival;
  nid  bigint;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;
  if p_tipo not in ('conecta4', 'memoria', 'dados', 'naval') then
    raise exception 'Juego no valido';
  end if;
  select valor into cfg from public.configuracion where clave = 'duelos';
  if p_monedas is null or p_creditos is null or p_monedas < 0 or p_creditos < 0
     or p_monedas > coalesce((cfg ->> 'max_monedas')::int, 1000)
     or p_creditos > coalesce((cfg ->> 'max_creditos')::int, 50) then
    raise exception 'Apuesta no valida';
  end if;

  if otro is null or not public.son_amigos(uid, otro) then
    raise exception 'Solo puedes retar a tus amigos';
  end if;

  perform 1 from public.jugadores where id in (uid, otro) order by id for update;
  perform public.duelos_limpiar(uid);
  perform public.duelos_limpiar(otro);

  if exists (select 1 from public.duelos
              where estado in ('pendiente', 'jugando') and (a = uid or b = uid)) then
    raise exception 'Ya tienes un duelo en curso. Termínalo antes de retar a otro amigo';
  end if;
  if exists (select 1 from public.duelos
              where estado in ('pendiente', 'jugando') and (a = otro or b = otro)) then
    raise exception 'Tu amigo ya está en un duelo. Prueba más tarde';
  end if;

  update public.jugadores
     set monedas = monedas - p_monedas, creditos = creditos - p_creditos
   where id = uid and monedas >= p_monedas and creditos >= p_creditos;
  if not found then
    raise exception 'No tienes saldo suficiente para esa apuesta';
  end if;

  -- los resultados viejos del retador ya no hacen falta
  update public.duelos set visto_a = true where a = uid and estado in ('terminado', 'cancelado');
  update public.duelos set visto_b = true where b = uid and estado in ('terminado', 'cancelado');

  insert into public.duelos (tipo, a, b, apuesta_monedas, apuesta_creditos)
  values (p_tipo, uid, otro, p_monedas, p_creditos)
  returning id into nid;

  return jsonb_build_object('id', nid);
end;
$$;

create or replace function public.responder_duelo(p_id bigint, p_aceptar boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid   uuid := auth.uid();
  d     public.duelos%rowtype;
  cfg   jsonb;
  seg   int;
  meta  int;
  ids   int[];
  lay   int[];
  v_pub jsonb;
  v_sec jsonb := '{}'::jsonb;
  prim  uuid;
  colocar int;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;
  perform public.duelos_limpiar(uid);

  select * into d from public.duelos where id = p_id for update;
  if not found or d.b <> uid or d.estado <> 'pendiente' then
    raise exception 'Ese reto ya no esta disponible';
  end if;

  if not coalesce(p_aceptar, false) then
    perform public.premiar(d.a, jsonb_build_object('monedas', d.apuesta_monedas, 'creditos', d.apuesta_creditos));
    update public.duelos
       set estado = 'cancelado', motivo = 'rechazado', visto_b = true, version = version + 1
     where id = d.id;
    return jsonb_build_object('estado', 'rechazado');
  end if;

  select valor into cfg from public.configuracion where clave = 'duelos';
  seg  := coalesce((cfg ->> 'turno_seg')::int, 180);
  meta := coalesce((cfg ->> 'meta_dados')::int, 50);
  colocar := coalesce((cfg ->> 'colocar_seg')::int, 240);

  perform 1 from public.jugadores where id in (d.a, d.b) order by id for update;
  update public.jugadores
     set monedas = monedas - d.apuesta_monedas, creditos = creditos - d.apuesta_creditos
   where id = uid and monedas >= d.apuesta_monedas and creditos >= d.apuesta_creditos;
  if not found then
    raise exception 'No tienes saldo suficiente para aceptar esta apuesta';
  end if;

  if d.tipo = 'conecta4' then
    v_pub := jsonb_build_object('tab', to_jsonb(array_fill(0, array[42])), 'ult', -1, 'linea', '[]'::jsonb);
  elsif d.tipo = 'memoria' then
    ids := array(select id from public.cartas where activa and rareza in ('comun', 'superbot', 'premium') order by random() limit 8);
    if coalesce(array_length(ids, 1), 0) < 8 then
      raise exception 'No hay suficientes cartas para jugar Memoria';
    end if;
    lay := array(select x from unnest(ids || ids) x order by random());
    v_pub := jsonb_build_object('v', to_jsonb(array_fill(0, array[16])), 'd', to_jsonb(array_fill(0, array[16])),
                                'p1', -1, 'mal', '[]'::jsonb, 'pts', '[0,0]'::jsonb);
    v_sec := jsonb_build_object('c', to_jsonb(lay));
  elsif d.tipo = 'naval' then
    v_pub := jsonb_build_object('fase', 'colocar', 'listo', '[false,false]'::jsonb,
                                'tiros_a', to_jsonb(array_fill(0, array[49])), 'tiros_b', to_jsonb(array_fill(0, array[49])),
                                'flota', '[4,4]'::jsonb, 'ult', -1, 'ult_res', 0, 'ult_quien', 0);
    v_sec := '{"fa":null,"fb":null}'::jsonb;
  else
    v_pub := jsonb_build_object('meta', meta, 'tot', '[0,0]'::jsonb, 'pot', 0, 'dado', 0,
                                'quien', 0, 'perdido', 0, 'guardado', 0);
  end if;

  prim := case when d.tipo = 'naval' then null when random() < 0.5 then d.a else d.b end;   -- el que empieza se sortea (en la Batalla naval, despues de colocar)
  update public.duelos
     set estado = 'jugando', pub = v_pub, sec = v_sec, turno = prim, version = 1,
         turno_vence = now() + make_interval(secs => case when d.tipo = 'naval' then colocar else seg end)
   where id = d.id;

  return jsonb_build_object('estado', 'jugando');
end;
$$;

create or replace function public.mover_duelo(p_id bigint, p_a int default null, p_datos jsonb default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  d   public.duelos%rowtype;
  cfg jsonb;
  res jsonb;
  g   uuid;
begin
  if uid is null then
    raise exception 'Debes iniciar sesion';
  end if;
  perform public.duelos_limpiar(uid);

  select * into d from public.duelos where id = p_id for update;
  if not found or (d.a <> uid and d.b <> uid) then
    raise exception 'Duelo no encontrado';
  end if;
  if d.estado <> 'jugando' then
    raise exception 'Esta partida ya termino';
  end if;
  if d.turno is null then
    if d.tipo <> 'naval' then
      raise exception 'No es tu turno';
    end if;
  elsif d.turno <> uid then
    raise exception 'No es tu turno';
  end if;

  res := case d.tipo
           when 'conecta4' then public.duelo_mover_conecta4(d, uid, p_a)
           when 'memoria'  then public.duelo_mover_memoria(d, uid, p_a)
           when 'naval'    then public.duelo_mover_naval(d, uid, p_a, p_datos)
           else public.duelo_mover_dados(d, uid, p_a)
         end;

  select valor into cfg from public.configuracion where clave = 'duelos';
  update public.duelos
     set pub = res -> 'pub', sec = coalesce(res -> 'sec', sec), version = version + 1,
         turno = (res ->> 'turno')::uuid,
         turno_vence = case when coalesce((res ->> 'mantener')::boolean, false) then turno_vence
                            else now() + make_interval(secs => coalesce((cfg ->> 'turno_seg')::int, 180)) end
   where id = d.id;

  if (res ->> 'fin')::boolean then
    g := (res ->> 'ganador')::uuid;
    perform public.duelo_terminar(d.id, g, case when g is null then 'empate' else 'victoria' end);
  end if;

  select * into d from public.duelos where id = p_id;
  return public.duelo_json(d, uid);
end;
$$;


-- PERMISOS -----------------------------------------------------------------------------------------
revoke execute on function public.duelo_mover_naval(public.duelos, uuid, int, jsonb) from public, anon, authenticated;
revoke execute on function public.mover_duelo(bigint, int, jsonb) from public, anon;
grant  execute on function public.mover_duelo(bigint, int, jsonb) to authenticated;

commit;

notify pgrst, 'reload schema';
