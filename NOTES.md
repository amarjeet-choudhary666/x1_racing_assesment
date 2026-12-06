# Community Library — Assignment Notes

## Section 1: Setup
- Supabase project URL: https://cmckfypzlmdxpsxrkbjd.supabase.co
- Project ref: cmckfypzlmdxpsxrkbjd
- Region: (your chosen region)
- Database password: (saved separately — never share)

## Section 2: Part 1 — Migration bugs fixed
1. **Table ordering bug**: `loans` was created before `books`, but `loans.book_id` references `books(id)`. PostgreSQL requires the referenced table to exist first.
   - Fix: Moved the `books` table definition before `loans`.

2. **Column typo bug**: `loans` defined column `ratng` but the `CHECK` constraint referenced `rating`, which does not exist.
   - Fix: Renamed column `ratng` → `rating` to match `check (rating between 1 and 5)`.

3. **Missing RLS policy on books**: RLS was enabled on `books` but no SELECT policy existed, contradicting the public-catalogue requirement.
   - Fix: Added `books_public_read` policy: `create policy books_public_read on books for select using (true);`

Verification result (after running migration.sql):
- [1/3] three tables created ....... PASS
- [2/3] eight books seeded ......... PASS
- [3/3] eight loans seeded ......... PASS

## Section 3: Part 2 & Edge Function
- `migration_002.sql`: creates reservations for checked-out books, prevents
  duplicate open reservations by the same member, applies owner-only RLS, and
  marks the next reservation notified when a loan is returned.
- Edge Function `popular-books` deployed and verified: HTTP 200
- Function URL: https://cmckfypzlmdxpsxrkbjd.supabase.co/functions/v1/popular-books
- Function output: up to 3 books with `title`, `author`, and `borrow_count`.
- `supabase/config.toml` allows this read-only public function to be called without a user JWT.

## Section 4: Frontend (index.html)
- `index.html` created with Supabase client (CDN)
- Catalogue section loads all 8 books from `/rest/v1/books`
- Popular-books section loads up to 3 entries from the `popular-books` Edge Function.
- The project URL and public publishable key are configured in `index.html`.
- Member login and loan-history UI are intentionally omitted: they are not required
  by the assignment. Database RLS still protects member and loan records.

## Section 5: What I could not finish / got stuck on
- Confirm that `migration.sql` and `migration_002.sql` have been applied to the
  Supabase database, then test the reservation rules and return notification.
- Rotate the server secret that was shared in chat.
- Capture screenshots of the live catalogue and popular-books output.

## Section 6: Submission
- Folder contents:
  - migration.sql
  - migration_002.sql
  - supabase/functions/popular-books/index.ts
  - index.html (with keys filled in)
  - NOTES.md
  - screenshots (PASS lines, page with data)
  - credentials text file (project URL, anon key, function URL) — NO service role key
- Emailed to: jobs@X1Racing.in
- Subject: Full Name