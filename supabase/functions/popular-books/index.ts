import { createClient } from 'npm:@supabase/supabase-js@2';


const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'GET, OPTIONS',
};

type LoanWithBook = {
  book_id: string;
  books: { title: string; author: string } | { title: string; author: string }[] | null;
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  if (req.method !== 'GET') {
    return jsonResponse({ error: 'Method not allowed' }, 405);
  }

  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL');
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');

    if (!supabaseUrl || !serviceRoleKey) {
      return jsonResponse({ error: 'Missing Supabase configuration' }, 500);
    }

    const supabase = createClient(supabaseUrl, serviceRoleKey);
    const { data: loans, error } = await supabase
      .from('loans')
      .select('book_id, books(title, author)');

    if (error) {
      console.error('Failed to load loans for popular books:', error.message);
      return jsonResponse({ error: 'Failed to load popular books' }, 500);
    }

    const counts = new Map<string, { bookId: string; title: string; author: string; count: number }>();
    for (const loan of (loans ?? []) as LoanWithBook[]) {
      const current = counts.get(loan.book_id);
      if (current) {
        current.count++;
      } else {
        const book = Array.isArray(loan.books) ? loan.books[0] : loan.books;
        counts.set(loan.book_id, {
          bookId: loan.book_id,
          title: book?.title ?? 'Unknown',
          author: book?.author ?? 'Unknown',
          count: 1,
        });
      }
    }

    const popular = [...counts.values()]
      .sort((a, b) => b.count - a.count || a.title.localeCompare(b.title) || a.bookId.localeCompare(b.bookId))
      .slice(0, 3)
      .map(({ title, author, count }) => ({ title, author, borrow_count: count }));

    return jsonResponse(popular);
  } catch (error: unknown) {
    console.error('Unexpected error in popular-books function:', error);
    return jsonResponse({ error: 'Internal server error' }, 500);
  }
});
