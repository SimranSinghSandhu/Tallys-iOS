-- =====================================================================
-- Ledger — Supabase Schema, RLS, Storage & Daily Recurring Payments Cron
-- Run this entire script once in Supabase Dashboard -> SQL Editor
-- =====================================================================

-- 1. PROFILES
create table if not exists public.profiles (
    id uuid primary key references auth.users (id) on delete cascade,
    phone text,
    full_name text not null default '',
    email text not null default '',
    default_currency text not null default 'INR',
    updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

drop policy if exists "Users manage own profile" on public.profiles;
create policy "Users manage own profile"
    on public.profiles for all
    using (auth.uid() = id)
    with check (auth.uid() = id);

-- 2. CATEGORIES (supports 1-level subcategories via parent_id)
create table if not exists public.categories (
    id uuid primary key,
    user_id uuid not null references auth.users (id) on delete cascade,
    name text not null,
    color_hex text not null default '4B5248',
    icon_name text not null default 'tag',
    sort_order int not null default 0,
    is_system boolean not null default false,
    currency_code text,
    parent_id uuid references public.categories (id) on delete cascade,
    updated_at timestamptz not null default now()
);

create index if not exists idx_categories_user on public.categories (user_id);

alter table public.categories enable row level security;

drop policy if exists "Users manage own categories" on public.categories;
create policy "Users manage own categories"
    on public.categories for all
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);

-- 3. RECURRING PAYMENTS (Loans & Bills)
create table if not exists public.recurring_payments (
    id uuid primary key,
    user_id uuid not null references auth.users (id) on delete cascade,
    title text not null,
    amount double precision not null check (amount > 0),
    start_date timestamptz not null,
    end_date timestamptz not null,
    is_active boolean not null default true,
    category_id uuid references public.categories (id) on delete set null,
    processed_month_keys text[] not null default '{}',
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists idx_recurring_user on public.recurring_payments (user_id);

alter table public.recurring_payments enable row level security;

drop policy if exists "Users manage own recurring payments" on public.recurring_payments;
create policy "Users manage own recurring payments"
    on public.recurring_payments for all
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);

-- 4. EXPENSES
create table if not exists public.expenses (
    id uuid primary key,
    user_id uuid not null references auth.users (id) on delete cascade,
    title text not null default '',
    amount double precision not null check (amount > 0),
    date timestamptz not null,
    created_at timestamptz not null default now(),
    category_id uuid references public.categories (id) on delete cascade,
    recurring_payment_id uuid references public.recurring_payments (id) on delete set null,
    receipt_path text,
    updated_at timestamptz not null default now()
);

create index if not exists idx_expenses_user_date on public.expenses (user_id, date desc);

alter table public.expenses enable row level security;

drop policy if exists "Users manage own expenses" on public.expenses;
create policy "Users manage own expenses"
    on public.expenses for all
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);

-- 5. PRIVATE STORAGE BUCKET FOR RECEIPT PHOTOS
insert into storage.buckets (id, name, public)
values ('receipts', 'receipts', false)
on conflict (id) do nothing;

drop policy if exists "Users upload own receipts" on storage.objects;
create policy "Users upload own receipts"
    on storage.objects for insert
    with check (
        bucket_id = 'receipts'
        and auth.uid()::text = (storage.foldername(name))[1]
    );

drop policy if exists "Users read own receipts" on storage.objects;
create policy "Users read own receipts"
    on storage.objects for select
    using (
        bucket_id = 'receipts'
        and auth.uid()::text = (storage.foldername(name))[1]
    );

drop policy if exists "Users delete own receipts" on storage.objects;
create policy "Users delete own receipts"
    on storage.objects for delete
    using (
        bucket_id = 'receipts'
        and auth.uid()::text = (storage.foldername(name))[1]
    );

-- 6. SERVER-SIDE DAILY AUTO-INSERT FOR RECURRING PAYMENTS (pg_cron)
-- Runs daily at 03:30 UTC (09:00 AM IST) — inserts due loan/bill entries
-- even when the user hasn't opened the app.
create extension if not exists pg_cron;

create or replace function public.process_due_recurring_payments()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
    rec record;
    today_date date := (now() at time zone 'utc')::date;
    start_d date;
    end_d date;
    limit_d date;
    target_day int;
    cur_month date;
    last_day int;
    occ_day int;
    occ_date date;
    occ_ts timestamptz;
    m_key text;
    inserted_total int := 0;
begin
    for rec in
        select *
        from public.recurring_payments
        where is_active = true
    loop
        start_d := (rec.start_date at time zone 'utc')::date;
        end_d   := (rec.end_date at time zone 'utc')::date;
        limit_d := least(end_d, today_date);

        if start_d > limit_d then
            continue;
        end if;

        target_day := extract(day from start_d)::int;
        cur_month := date_trunc('month', start_d)::date;

        while cur_month <= date_trunc('month', limit_d)::date loop
            last_day := extract(day from (cur_month + interval '1 month - 1 day'))::int;
            occ_day := least(target_day, last_day);
            occ_date := make_date(
                extract(year from cur_month)::int,
                extract(month from cur_month)::int,
                occ_day
            );
            m_key := to_char(occ_date, 'YYYY-MM');

            if occ_date >= start_d
               and occ_date <= limit_d
               and not (m_key = any(rec.processed_month_keys)) then
                occ_ts := (occ_date::timestamp + interval '9 hours') at time zone 'utc';

                insert into public.expenses (
                    id, user_id, title, amount, date, created_at,
                    category_id, recurring_payment_id, updated_at
                ) values (
                    gen_random_uuid(),
                    rec.user_id,
                    rec.title,
                    rec.amount,
                    occ_ts,
                    now(),
                    rec.category_id,
                    rec.id,
                    now()
                );

                update public.recurring_payments
                set processed_month_keys = array_append(processed_month_keys, m_key),
                    updated_at = now()
                where id = rec.id;

                rec.processed_month_keys := array_append(rec.processed_month_keys, m_key);
                inserted_total := inserted_total + 1;
            end if;

            cur_month := (cur_month + interval '1 month')::date;
        end loop;
    end loop;

    return inserted_total;
end;
$$;

-- Unschedule previous job if re-running this script, then schedule daily
do $$
begin
    perform cron.unschedule('ledger-daily-recurring-payments');
exception when others then
    null;
end $$;

select cron.schedule(
    'ledger-daily-recurring-payments',
    '30 3 * * *',
    $$select public.process_due_recurring_payments();$$
);
