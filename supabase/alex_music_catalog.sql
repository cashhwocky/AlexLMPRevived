create table if not exists public.alex_music_catalog (
 id text primary key check (id ~ '^[a-z0-9_-]+$'),
 title text not null, artist text not null, album text not null,
 duration_seconds integer not null check(duration_seconds > 0),
 audio_url text not null check(audio_url like 'https://%'),
 license text not null, source_page text not null,
 published boolean not null default false
);
alter table public.alex_music_catalog enable row level security;
revoke all on public.alex_music_catalog from anon, authenticated;
grant select on public.alex_music_catalog to anon, authenticated;
create policy "Read published music only" on public.alex_music_catalog for select to anon, authenticated using (published);
insert into public.alex_music_catalog (id,title,artist,album,duration_seconds,audio_url,license,source_page,published) values
('bach-italian-presto','Italian Concerto – Presto','Radek Materka · J. S. Bach','Classical Collection',218,'https://upload.wikimedia.org/wikipedia/commons/1/1c/J._S._Bach_-_Italian_Concerto%2C_BWV._971_-_3._Presto.ogg','CC0','https://commons.wikimedia.org/wiki/File:J._S._Bach_-_Italian_Concerto,_BWV._971_-_3._Presto.ogg',true),
('chopin-rondo','Rondo for Piano and Orchestra, Op. 14','European Archive · Frédéric Chopin','Classical Collection',654,'https://upload.wikimedia.org/wikipedia/commons/b/be/Frederic_Chopin_-_Rondo_for_piano_and_orchestra%2C_Op._14.ogg','CC0','https://commons.wikimedia.org/wiki/File:Frederic_Chopin_-_Rondo_for_piano_and_orchestra,_Op._14.ogg',true),
('bach-goldberg-18','Goldberg Variations – Variation 18','Dave Grossman · J. S. Bach','Classical Collection',81,'https://upload.wikimedia.org/wikipedia/commons/1/10/988-v18.lehman1.ogg','CC0','https://commons.wikimedia.org/wiki/File:988-v18.lehman1.ogg',true);
