# A realtime guestbook with no backend: Supabase Auth, RLS and Realtime in ~100 lines

**Live demo:** https://exceldsign-tech.github.io/supabase-guestbook/ · **Code:** https://github.com/ExcelDsigN-tech/supabase-guestbook

I wanted to see how far I could get on Supabase with no server code at all. The result is a guestbook in one HTML file plus one SQL file. Anyone can read it, signed-in users can post and delete their own messages, and new posts show up in every open tab straight away.

## Setup (2 minutes)

1. Create a project at supabase.com.
2. Paste `schema.sql` into the SQL editor and run it.
3. In `index.html`, replace `YOUR-PROJECT` and `YOUR-PUBLISHABLE-KEY` with the values from **Project Settings → API**.
4. Under **Authentication → URL Configuration**, add the URL you serve the page from (for example `http://localhost:8000`).
5. Run `python3 -m http.server` and open the page in two tabs.

## The one idea: the database is the backend

The page talks straight to Postgres with a key that's visible to anyone. That's safe only because Row Level Security decides what each request may do:

```sql
create policy "insert own" on public.messages
  for insert to authenticated
  with check (user_id = auth.uid());
```

`auth.uid()` reads the user ID from the JWT that supabase-js attaches to every request. A client can't post as someone else. If it sends a forged `user_id`, the `with check` fails, and Postgres rejects the row before it's written.

The column defaults finish the job:

```sql
user_id uuid not null default auth.uid(),
```

So the insert from the browser is just `{ name, body }`. The server fills in *who* posted, and the client never gets to state it. `name` is only a display label the user picks.

## Validation lives in the schema

```sql
body text not null check (char_length(body) between 1 and 280)
```

The `maxlength` on the HTML input is only a convenience. The `check` constraint is the actual rule, and it holds no matter what client is calling.

## Realtime in two lines

```sql
alter publication supabase_realtime add table public.messages;
```

```js
supabase.channel('messages')
  .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'messages' },
      ({ new: m }) => list.prepend(render(m)))
  .subscribe();
```

Realtime reads Postgres's logical replication stream and checks the `select` policy before sending each change, so subscribers only receive rows they're allowed to read.

## Auth without passwords

`supabase.auth.signInWithOtp({ email })` sends a magic link. When the user clicks it, `onAuthStateChange` fires, and the UI swaps the login form for the post form. There are no password fields and no session code to write.

## Gotchas I hit

- **`permission denied for table messages` (42501)** even though the RLS policies exist. Newer Supabase projects don't grant tables created in SQL to the `anon`/`authenticated` roles, and Postgres checks those grants *before* RLS. The fix is an explicit `grant select ... to anon, authenticated`. RLS still decides which rows each role can touch.
- **Delete did nothing and gave no error.** I wrote `onclick = () => supabase.from('messages').delete().eq('id', id)` without `await`. supabase-js query builders are lazy *thenables*: the HTTP request is only sent when something awaits them. Always `await` and check `error`.
- **Realtime silently sends nothing** if you forget the `alter publication` line. The subscription still reports `SUBSCRIBED`.
- **DELETE events only carry the primary key** (default replica identity). That's enough to remove the `<li>`, but don't expect `old.body`.
- **My first version leaked emails.** I defaulted an `email` column from `auth.jwt() ->> 'email'` to show who posted. With `select using (true)`, every visitor could read every poster's address, both on the page and through the public API. RLS controls *rows*, not columns. I dropped the column and let users pick a display name instead.
- **Render with `textContent`, not `innerHTML`.** RLS protects your data, but it does nothing to stop XSS.

## What's next

Add a `profiles` table with display names, rate-limit posting with a Postgres function, or swap magic links for GitHub OAuth (one dashboard toggle and one `signInWithOAuth` call).
