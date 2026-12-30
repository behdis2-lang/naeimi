# Growthino product media and seller document storage

Status: proposal only; no bucket or policy has been created on the live project.

## Separate sensitivity zones
- `marketplace-product-images`: public read, image MIME allowlist, 5 MiB cap. Seller upload/update/delete is scoped to the seller UUID in the first path segment and owner/manager/catalog membership.
- `marketplace-seller-documents`: private bucket, PDF/JPEG/PNG allowlist, 10 MiB cap. Seller owner may upload into their own folder; only operations/superadmin can read, update or delete documents. No public read policy is defined.

## Product media metadata
`marketplace_product_media` records product/optional variant association, storage path, alt text, ordering, primary image and moderation state. An approved primary-image partial unique index prevents multiple primary images per product.

## Required server boundary
Storage upload does not approve or publish an image. A future server RPC must verify seller ownership of the product, path-to-seller consistency, product/variant relationship, file count, allowed state transitions and audit trail before metadata is accepted. Public storefront queries must return only approved media for public products.

## Mandatory staging checks
Test anonymous document denial, seller A/B isolation, seller role changes, cross-folder upload/delete attempts, MIME and size enforcement, admin review access, orphan-object cleanup, moderation rejection and public-cache invalidation. Existing educational media buckets and policies must remain untouched.
