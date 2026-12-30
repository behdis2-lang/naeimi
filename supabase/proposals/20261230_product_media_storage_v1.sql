-- PROPOSAL ONLY — NOT APPLIED TO LIVE SUPABASE.
-- Product media metadata and private seller verification document storage.
-- Do not apply until storage schema, bucket ownership and role tests pass in staging.
begin;

create table if not exists public.marketplace_product_media (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.marketplace_products(id) on delete restrict,
  variant_id uuid references public.marketplace_product_variants(id) on delete restrict,
  storage_path text not null unique,
  alt_text text not null default '',
  sort_order integer not null default 0,
  is_primary boolean not null default false,
  moderation_status text not null default 'pending_review'
    check (moderation_status in ('pending_review','approved','rejected')),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists marketplace_product_media_product_idx
  on public.marketplace_product_media(product_id,sort_order,id);
create unique index if not exists marketplace_product_media_one_primary_idx
  on public.marketplace_product_media(product_id)
  where is_primary and moderation_status='approved';

alter table public.marketplace_product_media enable row level security;
revoke all on public.marketplace_product_media from anon,authenticated;

-- Buckets are intentionally named and separated by data sensitivity.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values
 ('marketplace-product-images','marketplace-product-images',false,5242880,
  array['image/jpeg','image/png','image/webp','image/avif']),
 ('marketplace-seller-documents','marketplace-seller-documents',false,10485760,
  array['application/pdf','image/jpeg','image/png'])
on conflict (id) do nothing;

-- Product images are stored privately; only approved media for a published product
-- with at least one currently public seller listing is readable.
drop policy if exists marketplace_product_images_public_read on storage.objects;
create policy marketplace_product_images_public_read
on storage.objects for select to anon,authenticated
using (
  bucket_id='marketplace-product-images'
  and exists (
    select 1
    from public.marketplace_product_media pm
    join public.marketplace_products p on p.id=pm.product_id
    where pm.storage_path=name
      and pm.moderation_status='approved'
      and p.moderation_status='published'
      and exists (
        select 1
        from public.marketplace_seller_listings sl
        where sl.variant_id=coalesce(pm.variant_id,sl.variant_id)
          and public.marketplace_listing_is_public(sl.seller_id,sl.variant_id)
          and exists (
            select 1
            from public.marketplace_product_variants v
            where v.id=sl.variant_id and v.product_id=pm.product_id
          )
      )
  )
);

-- Authenticated seller upload is restricted to their own seller UUID folder.
-- First path segment must be seller_id; second segment must be product_id.
drop policy if exists marketplace_product_images_seller_insert on storage.objects;
create policy marketplace_product_images_seller_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='marketplace-product-images'
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
  and public.marketplace_seller_has_any_role(
    ((storage.foldername(name))[1])::uuid,
    array['owner','manager','catalog']
  )
);

drop policy if exists marketplace_product_images_seller_update on storage.objects;
create policy marketplace_product_images_seller_update
on storage.objects for update to authenticated
using (
  bucket_id='marketplace-product-images'
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
  and public.marketplace_seller_has_any_role(
    ((storage.foldername(name))[1])::uuid,
    array['owner','manager','catalog']
  )
)
with check (
  bucket_id='marketplace-product-images'
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
  and public.marketplace_seller_has_any_role(
    ((storage.foldername(name))[1])::uuid,
    array['owner','manager','catalog']
  )
);

drop policy if exists marketplace_product_images_seller_delete on storage.objects;
create policy marketplace_product_images_seller_delete
on storage.objects for delete to authenticated
using (
  bucket_id='marketplace-product-images'
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
  and public.marketplace_seller_has_any_role(
    ((storage.foldername(name))[1])::uuid,
    array['owner','manager','catalog']
  )
);

-- Seller verification documents are private. Seller members may upload only to
-- their seller folder; reads are reserved to operations/superadmin review roles.
drop policy if exists marketplace_seller_docs_upload on storage.objects;
create policy marketplace_seller_docs_upload
on storage.objects for insert to authenticated
with check (
  bucket_id='marketplace-seller-documents'
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
  and public.marketplace_seller_has_any_role(
    ((storage.foldername(name))[1])::uuid,
    array['owner']
  )
);

drop policy if exists marketplace_seller_docs_admin_read on storage.objects;
create policy marketplace_seller_docs_admin_read
on storage.objects for select to authenticated
using (
  bucket_id='marketplace-seller-documents'
  and public.marketplace_has_admin_role(array['operations','superadmin'])
);

drop policy if exists marketplace_seller_docs_admin_update on storage.objects;
create policy marketplace_seller_docs_admin_update
on storage.objects for update to authenticated
using (
  bucket_id='marketplace-seller-documents'
  and public.marketplace_has_admin_role(array['operations','superadmin'])
)
with check (
  bucket_id='marketplace-seller-documents'
  and public.marketplace_has_admin_role(array['operations','superadmin'])
);

drop policy if exists marketplace_seller_docs_admin_delete on storage.objects;
create policy marketplace_seller_docs_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id='marketplace-seller-documents'
  and public.marketplace_has_admin_role(array['operations','superadmin'])
);

commit;

-- IMPORTANT: product media metadata writes must be performed by a reviewed server RPC
-- that confirms product ownership, path/product/seller consistency, file count and
-- moderation state. Uploading an object alone never publishes an image.
-- Review storage.foldername behavior, seller ID path convention, MIME/size enforcement,
-- public cache behavior, admin moderation and existing storage policies before staging.
