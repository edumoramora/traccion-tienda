-- =========================================================
-- Tracción · esquema de la tienda (Supabase / Postgres)
-- =========================================================

-- Catálogo
create table if not exists public.products (
  id          int primary key,
  name        text not null,
  brand       text not null,
  category    text not null check (category in ('running','basket','lifestyle','trail')),
  gender      text not null check (gender in ('hombre','mujer','unisex')),
  price       numeric(8,2) not null check (price > 0),
  old_price   numeric(8,2) check (old_price is null or old_price > price),
  rating      numeric(2,1) not null default 0 check (rating between 0 and 5),
  is_new      boolean not null default false,
  colorways   text[] not null,
  sizes       int[]  not null,
  active      boolean not null default true,
  created_at  timestamptz not null default now()
);

-- Suscriptores del newsletter
create table if not exists public.newsletter_subscribers (
  id          bigint generated always as identity primary key,
  email       text not null unique check (email ~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'),
  created_at  timestamptz not null default now()
);

-- Pedidos y sus líneas
create table if not exists public.orders (
  id          uuid primary key default gen_random_uuid(),
  email       text not null,
  status      text not null default 'pendiente' check (status in ('pendiente','pagado','enviado','cancelado')),
  subtotal    numeric(10,2) not null default 0,
  shipping    numeric(10,2) not null default 0,
  total       numeric(10,2) not null default 0,
  created_at  timestamptz not null default now()
);

create table if not exists public.order_items (
  id          bigint generated always as identity primary key,
  order_id    uuid not null references public.orders(id) on delete cascade,
  product_id  int  not null references public.products(id),
  colorway    text not null,
  size        int  not null,
  qty         int  not null check (qty between 1 and 9),
  unit_price  numeric(8,2) not null
);
create index if not exists order_items_order_id_idx on public.order_items(order_id);

-- Seguridad (RLS): la clave pública solo puede leer el catálogo y suscribirse.
alter table public.products               enable row level security;
alter table public.newsletter_subscribers enable row level security;
alter table public.orders                 enable row level security;
alter table public.order_items            enable row level security;

drop policy if exists "Catalogo publico" on public.products;
create policy "Catalogo publico" on public.products
  for select to anon, authenticated using (active);

drop policy if exists "Cualquiera puede suscribirse" on public.newsletter_subscribers;
create policy "Cualquiera puede suscribirse" on public.newsletter_subscribers
  for insert to anon, authenticated with check (true);
-- orders y order_items no tienen políticas: nadie las lee ni escribe con la clave pública.
-- Los pedidos solo entran por la función place_order, que recalcula precios en el servidor.

create or replace function public.place_order(p_email text, p_items jsonb)
returns table (pedido_id uuid, importe numeric)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order uuid;
  v_sub   numeric := 0;
  v_ship  numeric;
  it      jsonb;
  p       public.products%rowtype;
  v_qty   int;
  v_size  int;
  v_cw    text;
begin
  if p_email is null or p_email !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'Email no válido';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 20 then
    raise exception 'La cesta está vacía o tiene demasiadas líneas';
  end if;

  insert into public.orders (email) values (lower(trim(p_email))) returning id into v_order;

  for it in select value from jsonb_array_elements(p_items) loop
    v_qty  := (it->>'qty')::int;
    v_size := (it->>'size')::int;
    v_cw   := it->>'cw';
    select * into p from public.products where id = (it->>'id')::int and active;
    if not found then raise exception 'Producto % no disponible', it->>'id'; end if;
    if v_size is null or not (v_size = any(p.sizes)) then raise exception 'Talla % agotada en %', v_size, p.name; end if;
    if v_cw is null or not (v_cw = any(p.colorways)) then raise exception 'Color no disponible en %', p.name; end if;
    if v_qty is null or v_qty < 1 or v_qty > 9 then raise exception 'Cantidad no válida'; end if;

    insert into public.order_items (order_id, product_id, colorway, size, qty, unit_price)
    values (v_order, p.id, v_cw, v_size, v_qty, p.price);
    v_sub := v_sub + p.price * v_qty;
  end loop;

  v_ship := case when v_sub >= 60 then 0 else 4.95 end;
  update public.orders set subtotal = v_sub, shipping = v_ship, total = v_sub + v_ship where id = v_order;

  return query select v_order, v_sub + v_ship;
end;
$$;

revoke all on function public.place_order(text, jsonb) from public;
grant execute on function public.place_order(text, jsonb) to anon, authenticated;

-- Productos de ejemplo
insert into public.products (id, name, brand, category, gender, price, old_price, rating, is_new, colorways, sizes) values
(1, 'Pista 3', 'Velta', 'running', 'unisex', 129, null, 4.7, true, array['naranja', 'negro', 'blanco'], array[36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46]),
(2, 'Pista 2', 'Velta', 'running', 'unisex', 99, 129, 4.5, false, array['gris', 'azul'], array[38, 39, 40, 42, 43, 45, 46]),
(3, 'Tempo', 'Norde', 'running', 'mujer', 115, null, 4.6, true, array['rojo', 'blanco'], array[36, 37, 38, 39, 40, 41, 42]),
(4, 'Alto', 'Norde', 'running', 'hombre', 119, null, 4.3, false, array['negro', 'azul'], array[39, 40, 41, 42, 43, 44, 45, 46]),
(5, 'Fondo', 'Kora', 'running', 'mujer', 89, 110, 4.2, false, array['beige', 'verde'], array[36, 37, 39, 40, 41]),
(6, 'Duelo', 'Arco', 'basket', 'hombre', 139, null, 4.8, true, array['blanco', 'rojo'], array[40, 41, 42, 43, 44, 45, 46]),
(7, 'Duelo Low', 'Arco', 'basket', 'unisex', 119, 139, 4.4, false, array['negro', 'naranja'], array[38, 39, 40, 41, 42, 43, 44, 46]),
(8, 'Rebote', 'Arco', 'basket', 'hombre', 159, null, 4.6, false, array['azul', 'gris'], array[40, 41, 42, 43, 44, 45, 46]),
(9, 'Pívot', 'Norde', 'basket', 'mujer', 109, null, 4.1, false, array['blanco', 'verde'], array[36, 37, 38, 39, 40, 41, 42]),
(10, 'Plaza', 'Kora', 'lifestyle', 'unisex', 79, null, 4.5, false, array['beige', 'blanco', 'negro'], array[36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46]),
(11, 'Plaza Ante', 'Kora', 'lifestyle', 'mujer', 95, null, 4.7, true, array['gris', 'beige'], array[36, 37, 38, 39, 40, 41]),
(12, 'Barrio', 'Velta', 'lifestyle', 'hombre', 85, 105, 4.0, false, array['verde', 'negro'], array[40, 41, 43, 44, 45, 46]),
(13, 'Retro 84', 'Arco', 'lifestyle', 'unisex', 109, null, 4.6, false, array['blanco', 'azul'], array[37, 38, 39, 40, 41, 42, 43, 44, 45]),
(14, 'Lona', 'Norde', 'lifestyle', 'unisex', 59, null, 4.2, false, array['rojo', 'negro', 'blanco'], array[36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46]),
(15, 'Sendero GTX', 'Kora', 'trail', 'hombre', 149, null, 4.8, true, array['verde', 'gris'], array[40, 41, 42, 43, 44, 45, 46]),
(16, 'Sendero', 'Kora', 'trail', 'mujer', 112, 149, 4.4, false, array['naranja', 'azul'], array[36, 38, 39, 40, 41, 42]),
(17, 'Cresta', 'Velta', 'trail', 'unisex', 139, null, 4.5, false, array['negro', 'beige'], array[37, 38, 39, 40, 41, 42, 43, 44, 45, 46]),
(18, 'Risco', 'Norde', 'trail', 'hombre', 109, 139, 4.3, false, array['gris', 'naranja'], array[40, 41, 42, 43, 44, 45, 46]),
(19, 'Vuelo Carbon', 'Velta', 'running', 'unisex', 219, null, 4.9, true, array['blanco', 'naranja'], array[38, 39, 40, 41, 42, 43, 44, 45, 46]),
(20, 'Calle Mid', 'Arco', 'lifestyle', 'hombre', 129, null, 4.3, false, array['negro', 'rojo'], array[40, 41, 42, 43, 44, 45, 46])
on conflict (id) do update set
  name = excluded.name, brand = excluded.brand, category = excluded.category, gender = excluded.gender,
  price = excluded.price, old_price = excluded.old_price, rating = excluded.rating, is_new = excluded.is_new,
  colorways = excluded.colorways, sizes = excluded.sizes;
