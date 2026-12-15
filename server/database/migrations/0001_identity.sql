begin;

create extension if not exists pgcrypto;
create extension if not exists citext;

create table users (
    id bigint generated always as identity primary key,
    business_id uuid not null default gen_random_uuid(),
    email citext,
    status text not null default 'active',
    email_verified_at timestamptz,
    last_active_at timestamptz,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),

    constraint users_business_id_key unique (business_id),
    constraint users_email_key unique (email),
    constraint users_status_check
        check (status in ('active', 'restricted', 'suspended', 'deletion_pending', 'deleted')),
    constraint users_email_not_blank_check
        check (email is null or length(btrim(email::text)) > 0),
    constraint users_email_canonical_check
        check (email is null or email::text = lower(btrim(email::text)))
);

comment on column users.id is
    'Internal database user ID. Never expose through the public API.';
comment on column users.business_id is
    'Opaque public user identifier returned by the API.';
comment on column users.email is
    'Canonical account email. Nullable because an Apple identity may not supply it on a later authorization.';

create table auth_identities (
    id bigint generated always as identity primary key,
    user_id bigint not null references users(id) on delete cascade,
    provider text not null,
    provider_subject text not null,
    verified_at timestamptz not null,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),
    last_authenticated_at timestamptz,

    constraint auth_identities_provider_check
        check (provider in ('email', 'apple')),
    constraint auth_identities_provider_subject_key
        unique (provider, provider_subject),
    constraint auth_identities_user_provider_key
        unique (user_id, provider),
    constraint auth_identities_subject_not_blank_check
        check (length(btrim(provider_subject)) > 0),
    constraint auth_identities_email_subject_canonical_check
        check (provider <> 'email' or provider_subject = lower(btrim(provider_subject)))
);

comment on column auth_identities.provider_subject is
    'Canonical email for email auth; verified Apple sub claim for Apple auth.';

create table email_auth_challenges (
    id uuid primary key default gen_random_uuid(),
    email citext not null,
    code_digest bytea not null,
    failed_attempts smallint not null default 0,
    expires_at timestamptz not null,
    consumed_at timestamptz,
    request_ip inet,
    created_at timestamptz not null default now(),

    constraint email_auth_challenges_email_not_blank_check
        check (length(btrim(email::text)) > 0),
    constraint email_auth_challenges_email_canonical_check
        check (email::text = lower(btrim(email::text))),
    constraint email_auth_challenges_failed_attempts_check
        check (failed_attempts between 0 and 5),
    constraint email_auth_challenges_expiry_check
        check (expires_at > created_at),
    constraint email_auth_challenges_consumed_at_check
        check (consumed_at is null or consumed_at >= created_at)
);

create unique index email_auth_challenges_pending_email_key
    on email_auth_challenges (email)
    where consumed_at is null;

create index email_auth_challenges_expiry_idx
    on email_auth_challenges (expires_at);

comment on column email_auth_challenges.code_digest is
    'HMAC digest of the one-time code using a server-side secret; never store the plaintext code.';

create table profiles (
    user_id bigint primary key references users(id) on delete cascade,
    display_name text,
    bio text,
    avatar_key text,
    city_code text,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),

    constraint profiles_display_name_length_check
        check (display_name is null or char_length(display_name) between 1 and 50),
    constraint profiles_bio_length_check
        check (bio is null or char_length(bio) <= 500)
);

create table auth_sessions (
    id uuid primary key default gen_random_uuid(),
    user_id bigint not null references users(id) on delete cascade,
    refresh_token_hash text not null,
    user_agent text,
    ip_address inet,
    expires_at timestamptz not null,
    revoked_at timestamptz,
    created_at timestamptz not null default now(),
    last_used_at timestamptz,

    constraint auth_sessions_refresh_token_hash_key unique (refresh_token_hash),
    constraint auth_sessions_expiry_check check (expires_at > created_at)
);

create index auth_sessions_active_user_idx
    on auth_sessions (user_id, expires_at desc)
    where revoked_at is null;

create or replace function set_updated_at()
returns trigger
language plpgsql
as $$
begin
    new.updated_at = now();
    return new;
end;
$$;

create trigger users_set_updated_at
before update on users
for each row execute function set_updated_at();

create trigger auth_identities_set_updated_at
before update on auth_identities
for each row execute function set_updated_at();

create trigger profiles_set_updated_at
before update on profiles
for each row execute function set_updated_at();

commit;
