-- Sweet Area Supabase schema
-- Run this in Supabase SQL Editor

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  phone text,
  email text,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  name_en text not null,
  description text,
  price numeric(10,2) not null check (price >= 0),
  image_url text,
  is_active boolean default true,
  created_at timestamptz default now()
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete set null,
  order_number text unique not null default 'SA-' || substr(md5(random()::text), 1, 8),
  status text not null default 'pending' check (status in ('pending','confirmed','preparing','shipping','delivered','cancelled')),
  payment_method text not null default 'cash' check (payment_method in ('cash','benefit','card')),
  delivery boolean default false,
  delivery_fee numeric(10,2) default 0,
  total numeric(10,2) not null default 0,
  notes text,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

alter table public.orders add column if not exists delivery_address text;
alter table public.orders add column if not exists customer_phone text;

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid references public.orders(id) on delete cascade,
  product_id uuid references public.products(id) on delete restrict,
  product_name text not null,
  quantity integer not null default 1 check (quantity > 0),
  unit_price numeric(10,2) not null,
  total numeric(10,2) not null,
  created_at timestamptz default now()
);

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid references public.orders(id) on delete cascade,
  provider text not null,
  status text not null default 'pending' check (status in ('pending','completed','failed','refunded')),
  amount numeric(10,2) not null,
  transaction_ref text,
  created_at timestamptz default now()
);

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, email)
  values (
    new.id,
    new.raw_user_meta_data ->> 'full_name',
    new.email
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

create or replace function public.update_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists profiles_updated_at on public.profiles;
create trigger profiles_updated_at
before update on public.profiles
for each row execute procedure public.update_updated_at();

drop trigger if exists orders_updated_at on public.orders;
create trigger orders_updated_at
before update on public.orders
for each row execute procedure public.update_updated_at();

insert into public.products (name, name_en, description, price, image_url)
values
  ('شوكولاتة بالحليب', 'Milk Chocolate', 'شوكولاتة بالحليب كريمية', 5.00, 'https://images.unsplash.com/photo-1549007994-cb92caebd54b?w=400'),
  ('شوكولاتة داكنة', 'Dark Chocolate', 'مزيج غني من الكاكاو', 6.00, 'https://images.unsplash.com/photo-1548848864-b0f8e5b8a659?w=400'),
  ('ترافلز فاخر', 'Premium Truffles', 'ترفليز فاخرة بملمس ناعم', 8.00, 'https://images.unsplash.com/photo-1599599810769-bcde5a160d32?w=400')
on conflict do nothing;

alter table public.profiles enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.payments enable row level security;

drop policy if exists "Profiles are viewable by owner" on public.profiles;
drop policy if exists "Profiles can be updated by owner" on public.profiles;
drop policy if exists "Products are viewable to all" on public.products;
drop policy if exists "Users can create their own orders" on public.orders;
drop policy if exists "Users can view their own orders" on public.orders;
drop policy if exists "Users can update their own orders" on public.orders;
drop policy if exists "Users can create order items for their own orders" on public.order_items;
drop policy if exists "Users can view order items for their own orders" on public.order_items;
drop policy if exists "Users can create their own payment records" on public.payments;
drop policy if exists "Users can view their own payment records" on public.payments;

create policy "Profiles are viewable by owner"
on public.profiles for select
using (auth.uid() = id);

create policy "Profiles can be updated by owner"
on public.profiles for update
using (auth.uid() = id)
with check (auth.uid() = id);

create policy "Products are viewable to all"
on public.products for select
using (true);

create policy "Users can create their own orders"
on public.orders for insert
with check (auth.uid() = user_id or user_id is null);

create policy "Users can view their own orders"
on public.orders for select
using (auth.uid() = user_id);

create policy "Users can update their own orders"
on public.orders for update
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

create policy "Users can create order items for their own orders"
on public.order_items for insert
with check (
  exists (
    select 1 from public.orders o
    where o.id = order_id and o.user_id = auth.uid()
  )
);

create policy "Users can view order items for their own orders"
on public.order_items for select
using (
  exists (
    select 1 from public.orders o
    where o.id = order_id and o.user_id = auth.uid()
  )
);

create policy "Users can create their own payment records"
on public.payments for insert
with check (
  exists (
    select 1 from public.orders o
    where o.id = order_id and o.user_id = auth.uid()
  )
);

create policy "Users can view their own payment records"
on public.payments for select
using (
  exists (
    select 1 from public.orders o
    where o.id = order_id and o.user_id = auth.uid()
  )
);
