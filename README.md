# 90 NORTH

Coaching-webapp: 90-dagendoelen, gewoonten, training, voeding, check-ins en metingen. NL / EN / PT.

- `app/index.html` – de app (statische pagina, host op Vercel)
- `supabase/schema.sql` – database, beveiliging (RLS) en besloten foto-opslag
- `supabase/charlie-schema.txt` – Charlies trainingsschema om in het coach-overzicht te plakken

## Opzetten
1. Supabase: SQL Editor → plak `supabase/schema.sql` → Run.
2. Supabase: Authentication → URL Configuration → Site URL = je Vercel-adres.
3. Zet `supabaseUrl` en `supabaseKey` (anon key) bovenin `app/index.html`.
4. Vercel: importeer deze repo, Root Directory = `app`.
5. Log één keer in en maak jezelf coach:
   `update public.profiles set role = 'coach' where email = 'JOUW@EMAIL';`
