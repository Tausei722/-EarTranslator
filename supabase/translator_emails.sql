-- EarTranslator: マーケティング用メールアドレスの収集
-- Supabase ダッシュボード → SQL Editor で実行する（再実行しても安全）。

create table if not exists public.translator_emails (
  id bigint generated always as identity primary key,
  email text not null unique,
  source text not null check (source in ('apple', 'manual')),
  apple_user_id text check (char_length(apple_user_id) <= 255 and apple_user_id ~ '^[0-9A-Za-z.]+$'),
  -- 端末ごとの登録解除トークン（同じアドレスを複数端末で登録できるよう配列。最新10件まで）
  delete_tokens text[] not null check (cardinality(delete_tokens) between 1 and 10),
  consented_at timestamptz not null default now(),
  platform text not null default 'ios' check (platform in ('ios', 'android')),
  app_version text check (char_length(app_version) <= 32 and app_version ~ '^[0-9A-Za-z][0-9A-Za-z.]*$'),
  created_at timestamptz not null default now(),
  -- クライアント検証は回避できるのでDB側でも形を強制する。
  -- 先頭が = + - @ ではない（CSV数式インジェクション対策）、空白・制御文字なし、
  -- local@domain.tld の形（@ はちょうど1つ、ドメインの先頭・末尾以外に . がある）、254文字（unicode scalar）以内。
  -- RegistrationKit の EmailAddress.isValid と同じ規則に保つこと。
  constraint translator_emails_email_shape check (
    char_length(email) <= 254
    and email ~ '^[^@[:space:][:cntrl:]=+-][^@[:space:][:cntrl:]]*@[^@[:space:][:cntrl:]]+\.[^@[:space:][:cntrl:]]+$'
  )
);

alter table public.translator_emails enable row level security;
-- ポリシーは作らない（anon / authenticated は表を直接触れない）

create or replace function public.register_email(
  p_email text,
  p_source text,
  p_apple_user_id text,
  p_delete_token text,
  p_app_version text,
  p_platform text default 'ios'
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if p_delete_token is null or char_length(p_delete_token) not between 16 and 64 then
    raise exception 'invalid delete token';
  end if;

  insert into translator_emails (email, source, apple_user_id, delete_tokens, app_version, platform)
  values (lower(trim(p_email)), p_source, p_apple_user_id, array[p_delete_token], p_app_version, p_platform)
  on conflict (email) do update set
    -- 既存トークンは残し、新しいトークンを末尾に追加（重複は除去）して最新10件だけ保持する
    delete_tokens = (
      select coalesce(array_agg(s.t order by s.ord), '{}')
      from (
        select u.t, u.ord
        from unnest(array_append(array_remove(translator_emails.delete_tokens, p_delete_token), p_delete_token))
             with ordinality as u(t, ord)
        order by u.ord desc
        limit 10
      ) s
    ),
    consented_at = now(),
    source = excluded.source,
    apple_user_id = coalesce(excluded.apple_user_id, translator_emails.apple_user_id),
    app_version = excluded.app_version;
end;
$$;

create or replace function public.unregister_email(p_email text, p_delete_token text)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  delete from translator_emails
  where email = lower(trim(p_email))
    and p_delete_token = any(delete_tokens);
  return found;
end;
$$;

revoke all on function public.register_email(text, text, text, text, text, text) from public;
revoke all on function public.unregister_email(text, text) from public;
grant execute on function public.register_email(text, text, text, text, text, text) to anon, authenticated;
grant execute on function public.unregister_email(text, text) to anon, authenticated;
