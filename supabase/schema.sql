create extension if not exists pgcrypto;

drop table if exists inventory_allocations cascade;
drop table if exists inventory_events cascade;
drop table if exists inventory_items cascade;
drop table if exists departments cascade;
drop table if exists organizations cascade;
drop table if exists app_profiles cascade;

create table organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default now()
);

create table departments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references organizations (id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now()
);

create table app_profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  organization_id uuid references organizations (id) on delete set null,
  department_id uuid references departments (id) on delete set null,
  role text not null default 'staff',
  display_name text,
  created_at timestamptz not null default now(),
  constraint app_profiles_role_check
    check (role in ('owner', 'admin', 'staff', 'guest'))
);

create table inventory_items (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid references organizations (id) on delete cascade,
  department_id uuid references departments (id) on delete set null,
  is_guest boolean not null default false,
  code text not null,
  product_name text not null,
  description text,
  category text,
  quantity integer not null default 0,
  location text,
  status text not null default 'in_stock',
  scanned_at timestamptz not null default now(),
  last_scanned_at timestamptz,
  scan_count integer not null default 0,
  updated_at timestamptz not null default now(),
  image_url text,
  price numeric(12,2),
  min_stock_level integer not null default 2,
  max_stock_level integer,
  supplier text,
  last_action text,
  last_action_at timestamptz,
  last_actor_id uuid,
  last_actor_name text,
  last_actor_role text,
  last_device_id text,
  constraint inventory_items_status_check
    check (status in ('pending', 'in_stock', 'out_of_stock', 'low_stock', 'discontinued'))
);

drop index if exists inventory_items_code_key;
create unique index inventory_items_code_guest_key
  on inventory_items (code)
  where is_guest = true;
create unique index inventory_items_code_org_key
  on inventory_items (organization_id, department_id, code)
  where is_guest = false;
create index inventory_items_org_idx on inventory_items (organization_id);
create index inventory_items_dept_idx on inventory_items (department_id);
create index inventory_items_status_idx on inventory_items (status);
create index inventory_items_category_idx on inventory_items (category);
create index inventory_items_scanned_idx on inventory_items (last_scanned_at desc);
create index inventory_items_name_idx on inventory_items (product_name);

create table inventory_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid references organizations (id) on delete cascade,
  department_id uuid references departments (id) on delete set null,
  is_guest boolean not null default false,
  item_id uuid references inventory_items (id) on delete cascade,
  code text not null,
  scanned_at timestamptz not null default now(),
  action text not null,
  mode text not null,
  source text,
  quantity_delta integer not null,
  quantity_after integer,
  actor_id uuid,
  actor_name text,
  actor_role text,
  device_id text,
  notes text,
  metadata jsonb
);

create index inventory_events_org_idx on inventory_events (organization_id);
create index inventory_events_dept_idx on inventory_events (department_id);
create index inventory_events_code_idx on inventory_events (code);
create index inventory_events_scanned_idx on inventory_events (scanned_at desc);

create table inventory_allocations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid references organizations (id) on delete cascade,
  department_id uuid references departments (id) on delete set null,
  is_guest boolean not null default false,
  item_id uuid references inventory_items (id) on delete cascade,
  allocation_type text not null,
  quantity integer not null,
  allocated_at timestamptz not null default now(),
  actor_id uuid,
  actor_name text,
  actor_role text,
  device_id text,
  notes text
);

create index inventory_allocations_org_idx on inventory_allocations (organization_id);
create index inventory_allocations_dept_idx on inventory_allocations (department_id);
create index inventory_allocations_item_idx on inventory_allocations (item_id);

create or replace function set_updated_at()
returns trigger as $$
begin
  new.updated_at = now();
  return new;
end;
$$ language plpgsql;

drop trigger if exists inventory_items_set_updated_at on inventory_items;
create trigger inventory_items_set_updated_at
before update on inventory_items
for each row execute function set_updated_at();

create or replace function current_org_id()
returns uuid
language sql
stable
as $$
  select organization_id from app_profiles where id = auth.uid();
$$;

create or replace function current_department_id()
returns uuid
language sql
stable
as $$
  select department_id from app_profiles where id = auth.uid();
$$;

create or replace function app_role()
returns text
language sql
stable
as $$
  select coalesce((select role from app_profiles where id = auth.uid()), 'guest');
$$;

create or replace function inventory_status(
  p_quantity integer,
  p_min_stock_level integer
)
returns text
language plpgsql
as $$
begin
  if p_quantity <= 0 then
    return 'out_of_stock';
  end if;

  if p_quantity <= coalesce(p_min_stock_level, 2) then
    return 'low_stock';
  end if;

  return 'in_stock';
end;
$$;

create or replace function sync_inventory_status()
returns trigger
language plpgsql
as $$
begin
  if new.status in ('pending', 'discontinued') then
    return new;
  end if;

  new.status := inventory_status(new.quantity, new.min_stock_level);
  return new;
end;
$$;

drop trigger if exists inventory_items_sync_status on inventory_items;
create trigger inventory_items_sync_status
before insert or update on inventory_items
for each row execute function sync_inventory_status();

create or replace function scan_inventory_item(
  p_code text,
  p_product_name text,
  p_category text default null,
  p_status text default null,
  p_quantity_delta integer default 1,
  p_description text default null,
  p_location text default null,
  p_price numeric default null,
  p_min_stock_level integer default null,
  p_max_stock_level integer default null,
  p_supplier text default null,
  p_action text default 'scan',
  p_mode text default 'check_in',
  p_source text default 'scanner',
  p_actor_id uuid default null,
  p_actor_name text default null,
  p_actor_role text default null,
  p_device_id text default null,
  p_organization_id uuid default null,
  p_department_id uuid default null,
  p_is_guest boolean default true
)
returns inventory_items
language plpgsql
as $$
declare
  v_item inventory_items;
  v_new_quantity integer;
  v_status text;
  v_org_id uuid;
  v_dept_id uuid;
  v_is_guest boolean;
begin
  v_org_id := coalesce(p_organization_id, current_org_id());
  v_dept_id := coalesce(p_department_id, current_department_id());
  v_is_guest := coalesce(p_is_guest, auth.role() = 'anon');

  select * into v_item
  from inventory_items
  where code = p_code
    and (
      (v_is_guest and is_guest = true)
      or (not v_is_guest and organization_id = v_org_id)
    )
  limit 1;

  if found then
    v_new_quantity := greatest(v_item.quantity + p_quantity_delta, 0);
    v_status := coalesce(
      p_status,
      inventory_status(v_new_quantity, coalesce(p_min_stock_level, v_item.min_stock_level))
    );

    update inventory_items
    set
      quantity = v_new_quantity,
      status = v_status,
      category = coalesce(p_category, category),
      product_name = coalesce(p_product_name, product_name),
      description = coalesce(p_description, description),
      location = coalesce(p_location, location),
      price = coalesce(p_price, price),
      min_stock_level = coalesce(p_min_stock_level, min_stock_level),
      max_stock_level = coalesce(p_max_stock_level, max_stock_level),
      supplier = coalesce(p_supplier, supplier),
      last_scanned_at = now(),
      scan_count = scan_count + 1,
      last_action = p_action,
      last_action_at = now(),
      last_actor_id = p_actor_id,
      last_actor_name = p_actor_name,
      last_actor_role = p_actor_role,
      last_device_id = p_device_id,
      organization_id = coalesce(organization_id, v_org_id),
      department_id = coalesce(department_id, v_dept_id),
      is_guest = v_is_guest
    where id = v_item.id
    returning * into v_item;
  else
    if p_quantity_delta < 0 then
      raise exception 'Cannot remove stock for unknown item %', p_code;
    end if;

    v_new_quantity := greatest(p_quantity_delta, 1);
    v_status := coalesce(
      p_status,
      inventory_status(v_new_quantity, p_min_stock_level)
    );

    insert into inventory_items (
      organization_id,
      department_id,
      is_guest,
      code,
      product_name,
      description,
      category,
      quantity,
      location,
      status,
      scanned_at,
      last_scanned_at,
      scan_count,
      image_url,
      price,
      min_stock_level,
      max_stock_level,
      supplier,
      last_action,
      last_action_at,
      last_actor_id,
      last_actor_name,
      last_actor_role,
      last_device_id
    )
    values (
      v_org_id,
      v_dept_id,
      v_is_guest,
      p_code,
      p_product_name,
      p_description,
      p_category,
      v_new_quantity,
      p_location,
      v_status,
      now(),
      now(),
      1,
      null,
      p_price,
      coalesce(p_min_stock_level, 2),
      p_max_stock_level,
      p_supplier,
      p_action,
      now(),
      p_actor_id,
      p_actor_name,
      p_actor_role,
      p_device_id
    )
    returning * into v_item;
  end if;

  insert into inventory_events (
    organization_id,
    department_id,
    is_guest,
    item_id,
    code,
    scanned_at,
    action,
    mode,
    source,
    quantity_delta,
    quantity_after,
    actor_id,
    actor_name,
    actor_role,
    device_id
  )
  values (
    v_item.organization_id,
    v_item.department_id,
    v_item.is_guest,
    v_item.id,
    v_item.code,
    now(),
    p_action,
    p_mode,
    p_source,
    p_quantity_delta,
    v_item.quantity,
    p_actor_id,
    p_actor_name,
    p_actor_role,
    p_device_id
  );

  return v_item;
end;
$$;

create or replace function allocate_inventory_item(
  p_code text,
  p_allocation_type text,
  p_quantity integer,
  p_notes text default null,
  p_actor_id uuid default null,
  p_actor_name text default null,
  p_actor_role text default null,
  p_device_id text default null,
  p_organization_id uuid default null,
  p_department_id uuid default null,
  p_is_guest boolean default true
)
returns inventory_items
language plpgsql
as $$
declare
  v_item inventory_items;
  v_new_quantity integer;
  v_status text;
  v_org_id uuid;
  v_dept_id uuid;
  v_is_guest boolean;
begin
  v_org_id := coalesce(p_organization_id, current_org_id());
  v_dept_id := coalesce(p_department_id, current_department_id());
  v_is_guest := coalesce(p_is_guest, auth.role() = 'anon');

  select * into v_item
  from inventory_items
  where code = p_code
    and (
      (v_is_guest and is_guest = true)
      or (not v_is_guest and organization_id = v_org_id)
    )
  limit 1;

  if not found then
    raise exception 'Item not found for allocation %', p_code;
  end if;

  v_new_quantity := greatest(v_item.quantity - p_quantity, 0);
  v_status := inventory_status(v_new_quantity, v_item.min_stock_level);

  update inventory_items
  set
    quantity = v_new_quantity,
    status = v_status,
    last_action = 'allocation',
    last_action_at = now(),
    last_actor_id = p_actor_id,
    last_actor_name = p_actor_name,
    last_actor_role = p_actor_role,
    last_device_id = p_device_id
  where id = v_item.id
  returning * into v_item;

  insert into inventory_allocations (
    organization_id,
    department_id,
    is_guest,
    item_id,
    allocation_type,
    quantity,
    actor_id,
    actor_name,
    actor_role,
    device_id,
    notes
  )
  values (
    v_item.organization_id,
    v_item.department_id,
    v_item.is_guest,
    v_item.id,
    p_allocation_type,
    p_quantity,
    p_actor_id,
    p_actor_name,
    p_actor_role,
    p_device_id,
    p_notes
  );

  insert into inventory_events (
    organization_id,
    department_id,
    is_guest,
    item_id,
    code,
    scanned_at,
    action,
    mode,
    source,
    quantity_delta,
    quantity_after,
    actor_id,
    actor_name,
    actor_role,
    device_id,
    notes
  )
  values (
    v_item.organization_id,
    v_item.department_id,
    v_item.is_guest,
    v_item.id,
    v_item.code,
    now(),
    'allocation',
    'allocation',
    'allocation',
    -p_quantity,
    v_item.quantity,
    p_actor_id,
    p_actor_name,
    p_actor_role,
    p_device_id,
    p_notes
  );

  return v_item;
end;
$$;

create or replace function inventory_analytics()
returns jsonb
language sql
as $$
  select jsonb_build_object(
    'totalItems', (select count(*) from inventory_items),
    'statusCounts', (
      select coalesce(jsonb_object_agg(status, count), '{}'::jsonb)
      from (
        select status, count(*) as count
        from inventory_items
        group by status
      ) counts
    ),
    'recentScans', (
      select coalesce(
        jsonb_agg(row_to_json(recent)),
        '[]'::jsonb
      )
      from (
        select id, code, product_name, quantity, status, last_scanned_at, last_actor_name, last_action
        from inventory_items
        order by last_scanned_at desc nulls last
        limit 20
      ) recent
    )
  );
$$;

alter table organizations enable row level security;
alter table departments enable row level security;
alter table app_profiles enable row level security;
alter table inventory_items enable row level security;
alter table inventory_events enable row level security;
alter table inventory_allocations enable row level security;

drop policy if exists "profiles read self" on app_profiles;
create policy "profiles read self"
  on app_profiles for select
  using (auth.uid() = id);

drop policy if exists "profiles update self" on app_profiles;
create policy "profiles update self"
  on app_profiles for update
  using (auth.uid() = id)
  with check (auth.uid() = id);

drop policy if exists "profiles insert self" on app_profiles;
create policy "profiles insert self"
  on app_profiles for insert
  with check (auth.uid() = id);

drop policy if exists "org read" on organizations;
create policy "org read"
  on organizations for select
  using (
    auth.role() <> 'anon' and id = current_org_id()
  );

drop policy if exists "org manage" on organizations;
create policy "org manage"
  on organizations for all
  using (
    auth.role() <> 'anon' and id = current_org_id() and app_role() in ('owner', 'admin')
  )
  with check (
    auth.role() <> 'anon' and id = current_org_id() and app_role() in ('owner', 'admin')
  );

drop policy if exists "dept read" on departments;
create policy "dept read"
  on departments for select
  using (
    auth.role() <> 'anon' and organization_id = current_org_id()
  );

drop policy if exists "dept manage" on departments;
create policy "dept manage"
  on departments for all
  using (
    auth.role() <> 'anon' and organization_id = current_org_id() and app_role() in ('owner', 'admin')
  )
  with check (
    auth.role() <> 'anon' and organization_id = current_org_id() and app_role() in ('owner', 'admin')
  );

drop policy if exists "inventory read" on inventory_items;
create policy "inventory read"
  on inventory_items for select
  using (
    (auth.role() = 'anon' and is_guest = true)
    or (
      auth.role() <> 'anon'
      and organization_id = current_org_id()
      and (
        app_role() in ('owner', 'admin')
        or department_id is null
        or department_id = current_department_id()
      )
    )
  );

drop policy if exists "inventory write" on inventory_items;
create policy "inventory write"
  on inventory_items for insert
  with check (
    (auth.role() = 'anon' and is_guest = true)
    or (
      auth.role() <> 'anon'
      and organization_id = current_org_id()
      and (
        app_role() in ('owner', 'admin')
        or department_id is null
        or department_id = current_department_id()
      )
    )
  );

drop policy if exists "inventory update" on inventory_items;
create policy "inventory update"
  on inventory_items for update
  using (
    (auth.role() = 'anon' and is_guest = true)
    or (
      auth.role() <> 'anon'
      and organization_id = current_org_id()
      and (
        app_role() in ('owner', 'admin')
        or department_id is null
        or department_id = current_department_id()
      )
    )
  )
  with check (
    (auth.role() = 'anon' and is_guest = true)
    or (
      auth.role() <> 'anon'
      and organization_id = current_org_id()
      and (
        app_role() in ('owner', 'admin')
        or department_id is null
        or department_id = current_department_id()
      )
    )
  );

drop policy if exists "inventory delete" on inventory_items;
create policy "inventory delete"
  on inventory_items for delete
  using (
    (auth.role() = 'anon' and is_guest = true)
    or (
      auth.role() <> 'anon'
      and organization_id = current_org_id()
      and app_role() in ('owner', 'admin')
    )
  );

drop policy if exists "events read" on inventory_events;
create policy "events read"
  on inventory_events for select
  using (
    (auth.role() = 'anon' and is_guest = true)
    or (
      auth.role() <> 'anon'
      and organization_id = current_org_id()
      and (
        app_role() in ('owner', 'admin')
        or department_id is null
        or department_id = current_department_id()
      )
    )
  );

drop policy if exists "events write" on inventory_events;
create policy "events write"
  on inventory_events for insert
  with check (
    (auth.role() = 'anon' and is_guest = true)
    or (
      auth.role() <> 'anon'
      and organization_id = current_org_id()
      and (
        app_role() in ('owner', 'admin')
        or department_id is null
        or department_id = current_department_id()
      )
    )
  );

drop policy if exists "allocations read" on inventory_allocations;
create policy "allocations read"
  on inventory_allocations for select
  using (
    (auth.role() = 'anon' and is_guest = true)
    or (
      auth.role() <> 'anon'
      and organization_id = current_org_id()
      and (
        app_role() in ('owner', 'admin')
        or department_id is null
        or department_id = current_department_id()
      )
    )
  );

drop policy if exists "allocations write" on inventory_allocations;
create policy "allocations write"
  on inventory_allocations for insert
  with check (
    (auth.role() = 'anon' and is_guest = true)
    or (
      auth.role() <> 'anon'
      and organization_id = current_org_id()
      and (
        app_role() in ('owner', 'admin')
        or department_id is null
        or department_id = current_department_id()
      )
    )
  );

do $$
begin
  alter publication supabase_realtime add table inventory_items;
exception when duplicate_object then
  null;
end $$;

do $$
begin
  alter publication supabase_realtime add table inventory_events;
exception when duplicate_object then
  null;
end $$;

do $$
begin
  alter publication supabase_realtime add table inventory_allocations;
exception when duplicate_object then
  null;
end $$;
