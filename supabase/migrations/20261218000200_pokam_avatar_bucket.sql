insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'pokam-avatars',
  'pokam-avatars',
  false,
  4194304,
  array['image/jpeg', 'image/png', 'image/webp']
);
