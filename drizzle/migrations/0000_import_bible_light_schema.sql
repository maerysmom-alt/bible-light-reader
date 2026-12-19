-- ===== sql/0000_init_bible_light_schema.sql =====
-- 1. Role enum and role table
CREATE TYPE public.app_role AS ENUM ('admin', 'moderator', 'user', 'super_admin', 'content_manager');

CREATE TABLE public.user_roles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  role public.app_role NOT NULL,
  UNIQUE (user_id, role)
);

GRANT SELECT ON public.user_roles TO authenticated;
GRANT ALL ON public.user_roles TO service_role;
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.has_role(_user_id uuid, _role public.app_role)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_roles WHERE user_id = _user_id AND role = _role
  )
$$;

CREATE OR REPLACE FUNCTION public.is_staff(_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_roles
    WHERE user_id = _user_id
      AND role IN ('super_admin', 'admin', 'content_manager', 'moderator')
  )
$$;

CREATE POLICY "Users can read own roles" ON public.user_roles
  FOR SELECT TO authenticated USING (user_id = auth.uid() OR public.is_staff(auth.uid()));

-- 2. Public Bible & Reference tables
CREATE TABLE public.translations (
  id text PRIMARY KEY,
  name text NOT NULL,
  language text NOT NULL,
  license text NOT NULL,
  published boolean NOT NULL DEFAULT true,
  has_strongs boolean NOT NULL DEFAULT false,
  sort integer NOT NULL DEFAULT 0,
  source_url text
);
GRANT SELECT ON public.translations TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.translations TO authenticated;
GRANT ALL ON public.translations TO service_role;
ALTER TABLE public.translations ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read published translations" ON public.translations FOR SELECT USING (published = true OR public.is_staff(auth.uid()));
CREATE POLICY "Staff manage translations" ON public.translations FOR ALL TO authenticated USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));

CREATE TABLE public.books (
  num integer PRIMARY KEY,
  osis text NOT NULL,
  name_fr text NOT NULL,
  name_en text NOT NULL,
  testament text NOT NULL,
  chapters integer NOT NULL
);
GRANT SELECT ON public.books TO anon, authenticated;
GRANT ALL ON public.books TO service_role;
ALTER TABLE public.books ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read books" ON public.books FOR SELECT USING (true);
CREATE POLICY "Staff manage books" ON public.books FOR ALL TO authenticated USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));

CREATE TABLE public.verses (
  translation_id text NOT NULL REFERENCES public.translations(id) ON DELETE CASCADE,
  book integer NOT NULL,
  chapter integer NOT NULL,
  verse integer NOT NULL,
  text text NOT NULL,
  PRIMARY KEY (translation_id, book, chapter, verse)
);
CREATE INDEX idx_verses_ref ON public.verses (translation_id, book, chapter);
GRANT SELECT ON public.verses TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.verses TO authenticated;
GRANT ALL ON public.verses TO service_role;
ALTER TABLE public.verses ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read verses" ON public.verses FOR SELECT USING (true);
CREATE POLICY "Staff manage verses" ON public.verses FOR ALL TO authenticated USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));

CREATE TABLE public.strongs (
  id text PRIMARY KEY,
  lang text NOT NULL,
  lemma text,
  translit text,
  pronunciation text,
  definition text,
  definition_fr text,
  derivation text,
  derivation_fr text,
  kjv_def text,
  kjv_def_fr text,
  i18n jsonb NOT NULL DEFAULT '{}'::jsonb,
  occurrences integer NOT NULL DEFAULT 0
);
GRANT SELECT ON public.strongs TO anon, authenticated;
GRANT ALL ON public.strongs TO service_role;
ALTER TABLE public.strongs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read strongs" ON public.strongs FOR SELECT USING (true);
CREATE POLICY "Staff manage strongs" ON public.strongs FOR ALL TO authenticated USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));

CREATE TABLE public.verse_strongs (
  book integer NOT NULL,
  chapter integer NOT NULL,
  verse integer NOT NULL,
  strong_id text NOT NULL,
  word text NOT NULL
);
CREATE INDEX idx_verse_strongs_sid ON public.verse_strongs (strong_id);
CREATE INDEX idx_verse_strongs_ref ON public.verse_strongs (book, chapter, verse);
GRANT SELECT ON public.verse_strongs TO anon, authenticated;
GRANT ALL ON public.verse_strongs TO service_role;
ALTER TABLE public.verse_strongs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read verse_strongs" ON public.verse_strongs FOR SELECT USING (true);

CREATE TABLE public.cross_refs (
  book integer NOT NULL,
  chapter integer NOT NULL,
  verse integer NOT NULL,
  to_book integer NOT NULL,
  to_chapter integer NOT NULL,
  to_verse integer NOT NULL,
  to_verse_end integer,
  votes integer NOT NULL DEFAULT 0
);
CREATE INDEX idx_cross_refs_from ON public.cross_refs (book, chapter, verse);
GRANT SELECT ON public.cross_refs TO anon, authenticated;
GRANT ALL ON public.cross_refs TO service_role;
ALTER TABLE public.cross_refs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read cross_refs" ON public.cross_refs FOR SELECT USING (true);

CREATE TABLE public.people (
  slug text PRIMARY KEY,
  name text NOT NULL,
  also_called text[],
  gender text,
  birth_year integer,
  death_year integer,
  min_year integer,
  max_year integer,
  father text[],
  mother text[],
  partners text[],
  siblings text[],
  children text[],
  description text,
  name_meaning text,
  name_meaning_fr text,
  verse_count integer NOT NULL DEFAULT 0
);
GRANT SELECT ON public.people TO anon, authenticated;
GRANT ALL ON public.people TO service_role;
ALTER TABLE public.people ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read people" ON public.people FOR SELECT USING (true);

CREATE TABLE public.places (
  slug text PRIMARY KEY,
  name text NOT NULL,
  feature_type text,
  lat double precision,
  lon double precision,
  comment text,
  description text,
  name_meaning text,
  name_meaning_fr text,
  verse_count integer NOT NULL DEFAULT 0
);
GRANT SELECT ON public.places TO anon, authenticated;
GRANT ALL ON public.places TO service_role;
ALTER TABLE public.places ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read places" ON public.places FOR SELECT USING (true);

CREATE TABLE public.events (
  id integer PRIMARY KEY,
  title text NOT NULL,
  start_year integer,
  duration text,
  sort_key double precision,
  book integer,
  chapter integer,
  verse integer,
  participants text[],
  places text[]
);
GRANT SELECT ON public.events TO anon, authenticated;
GRANT ALL ON public.events TO service_role;
ALTER TABLE public.events ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read events" ON public.events FOR SELECT USING (true);

CREATE TABLE public.entity_verses (
  kind text NOT NULL,
  slug text NOT NULL,
  book integer NOT NULL,
  chapter integer NOT NULL,
  verse integer NOT NULL
);
CREATE INDEX idx_entity_verses_lookup ON public.entity_verses (kind, slug);
GRANT SELECT ON public.entity_verses TO anon, authenticated;
GRANT ALL ON public.entity_verses TO service_role;
ALTER TABLE public.entity_verses ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read entity_verses" ON public.entity_verses FOR SELECT USING (true);

CREATE TABLE public.manual_books (
  id text PRIMARY KEY DEFAULT gen_random_uuid()::text,
  title text NOT NULL,
  author text,
  category text NOT NULL DEFAULT 'study',
  description text,
  published boolean NOT NULL DEFAULT true,
  sort integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON public.manual_books TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.manual_books TO authenticated;
GRANT ALL ON public.manual_books TO service_role;
ALTER TABLE public.manual_books ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read published manual_books" ON public.manual_books FOR SELECT USING (published = true OR public.is_staff(auth.uid()));
CREATE POLICY "Staff manage manual_books" ON public.manual_books FOR ALL TO authenticated USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));

CREATE TABLE public.manual_chapters (
  id text PRIMARY KEY DEFAULT gen_random_uuid()::text,
  book_id text NOT NULL REFERENCES public.manual_books(id) ON DELETE CASCADE,
  number integer NOT NULL,
  title text,
  content text NOT NULL DEFAULT ''
);
CREATE INDEX idx_manual_chapters_book ON public.manual_chapters (book_id, number);
GRANT SELECT ON public.manual_chapters TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.manual_chapters TO authenticated;
GRANT ALL ON public.manual_chapters TO service_role;
ALTER TABLE public.manual_chapters ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read manual_chapters" ON public.manual_chapters FOR SELECT USING (true);
CREATE POLICY "Staff manage manual_chapters" ON public.manual_chapters FOR ALL TO authenticated USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));

CREATE TABLE public.meditation_tracks (
  id text PRIMARY KEY,
  title text NOT NULL DEFAULT '',
  artist text NOT NULL DEFAULT '',
  url text NOT NULL DEFAULT '',
  minutes integer NOT NULL DEFAULT 0,
  sort integer NOT NULL DEFAULT 0,
  active boolean NOT NULL DEFAULT true,
  builtin boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON public.meditation_tracks TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.meditation_tracks TO authenticated;
GRANT ALL ON public.meditation_tracks TO service_role;
ALTER TABLE public.meditation_tracks ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Public read active meditation_tracks" ON public.meditation_tracks FOR SELECT USING (active = true OR public.is_staff(auth.uid()));
CREATE POLICY "Staff manage meditation_tracks" ON public.meditation_tracks FOR ALL TO authenticated USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));

-- 3. User-owned tables
CREATE TABLE public.bookmarks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid(),
  book integer NOT NULL,
  chapter integer NOT NULL,
  verse integer NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.bookmarks TO authenticated;
GRANT ALL ON public.bookmarks TO service_role;
ALTER TABLE public.bookmarks ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own bookmarks" ON public.bookmarks FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE TABLE public.highlights (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid(),
  book integer NOT NULL,
  chapter integer NOT NULL,
  verse integer NOT NULL,
  color text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.highlights TO authenticated;
GRANT ALL ON public.highlights TO service_role;
ALTER TABLE public.highlights ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own highlights" ON public.highlights FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE TABLE public.notes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid(),
  book integer NOT NULL,
  chapter integer NOT NULL,
  verse integer NOT NULL,
  content text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.notes TO authenticated;
GRANT ALL ON public.notes TO service_role;
ALTER TABLE public.notes ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own notes" ON public.notes FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE TABLE public.journal_entries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid(),
  kind text NOT NULL DEFAULT 'reflection',
  title text NOT NULL DEFAULT '',
  content text NOT NULL DEFAULT '',
  ref text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.journal_entries TO authenticated;
GRANT ALL ON public.journal_entries TO service_role;
ALTER TABLE public.journal_entries ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own journal_entries" ON public.journal_entries FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE TABLE public.memory_verses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid(),
  translation_id text NOT NULL,
  book integer NOT NULL,
  chapter integer NOT NULL,
  verse integer NOT NULL,
  text text NOT NULL,
  stage integer NOT NULL DEFAULT 0,
  reps integer NOT NULL DEFAULT 0,
  interval_days integer NOT NULL DEFAULT 0,
  ease double precision NOT NULL DEFAULT 2.5,
  due_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.memory_verses TO authenticated;
GRANT ALL ON public.memory_verses TO service_role;
ALTER TABLE public.memory_verses ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own memory_verses" ON public.memory_verses FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE TABLE public.prayers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid(),
  title text NOT NULL DEFAULT '',
  content text NOT NULL DEFAULT '',
  category text NOT NULL DEFAULT 'general',
  status text NOT NULL DEFAULT 'active',
  prayed_on text NOT NULL DEFAULT '',
  remind_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.prayers TO authenticated;
GRANT ALL ON public.prayers TO service_role;
ALTER TABLE public.prayers ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own prayers" ON public.prayers FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE TABLE public.reading_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid(),
  book integer NOT NULL,
  chapter integer NOT NULL,
  day date NOT NULL DEFAULT CURRENT_DATE,
  seconds integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.reading_log TO authenticated;
GRANT ALL ON public.reading_log TO service_role;
ALTER TABLE public.reading_log ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own reading_log" ON public.reading_log FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE TABLE public.reading_plans (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid(),
  title text NOT NULL DEFAULT '',
  days jsonb NOT NULL DEFAULT '[]'::jsonb,
  completed integer[] NOT NULL DEFAULT '{}'::integer[],
  thread_id text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.reading_plans TO authenticated;
GRANT ALL ON public.reading_plans TO service_role;
ALTER TABLE public.reading_plans ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own reading_plans" ON public.reading_plans FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE TABLE public.reading_progress (
  user_id uuid PRIMARY KEY DEFAULT auth.uid(),
  translation_id text NOT NULL,
  book integer NOT NULL,
  chapter integer NOT NULL,
  verse integer NOT NULL DEFAULT 1,
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.reading_progress TO authenticated;
GRANT ALL ON public.reading_progress TO service_role;
ALTER TABLE public.reading_progress ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own reading_progress" ON public.reading_progress FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE TABLE public.meditation_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid(),
  track_id text NOT NULL,
  day date NOT NULL DEFAULT CURRENT_DATE,
  seconds integer NOT NULL DEFAULT 0
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.meditation_log TO authenticated;
GRANT ALL ON public.meditation_log TO service_role;
ALTER TABLE public.meditation_log ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own meditation_log" ON public.meditation_log FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE TABLE public.quiz_progress (
  user_id uuid PRIMARY KEY DEFAULT auth.uid(),
  data jsonb NOT NULL DEFAULT '{}'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.quiz_progress TO authenticated;
GRANT ALL ON public.quiz_progress TO service_role;
ALTER TABLE public.quiz_progress ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own quiz_progress" ON public.quiz_progress FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE TABLE public.ai_threads (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid(),
  title text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.ai_threads TO authenticated;
GRANT ALL ON public.ai_threads TO service_role;
ALTER TABLE public.ai_threads ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own ai_threads" ON public.ai_threads FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE TABLE public.ai_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  thread_id uuid NOT NULL REFERENCES public.ai_threads(id) ON DELETE CASCADE,
  user_id uuid NOT NULL DEFAULT auth.uid(),
  msg_id text NOT NULL,
  role text NOT NULL,
  parts jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_ai_messages_thread ON public.ai_messages (thread_id, created_at);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.ai_messages TO authenticated;
GRANT ALL ON public.ai_messages TO service_role;
ALTER TABLE public.ai_messages ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users manage own ai_messages" ON public.ai_messages FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE TABLE public.subscriptions (
  user_id uuid PRIMARY KEY,
  plan text NOT NULL DEFAULT 'free',
  provider text NOT NULL DEFAULT 'none',
  status text NOT NULL DEFAULT 'inactive',
  current_period_end timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON public.subscriptions TO authenticated;
GRANT ALL ON public.subscriptions TO service_role;
ALTER TABLE public.subscriptions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users read own subscription" ON public.subscriptions FOR SELECT TO authenticated USING (user_id = auth.uid() OR public.is_staff(auth.uid()));

CREATE TABLE public.support_questions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid(),
  email text NOT NULL DEFAULT '',
  subject text NOT NULL,
  message text NOT NULL,
  status text NOT NULL DEFAULT 'open',
  reply text,
  replied_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.support_questions TO authenticated;
GRANT ALL ON public.support_questions TO service_role;
ALTER TABLE public.support_questions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users read own or staff read all support_questions" ON public.support_questions FOR SELECT TO authenticated USING (user_id = auth.uid() OR public.is_staff(auth.uid()));
CREATE POLICY "Users create own support_questions" ON public.support_questions FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid());
CREATE POLICY "Staff update support_questions" ON public.support_questions FOR UPDATE TO authenticated USING (public.is_staff(auth.uid()));

-- 4. Staff / Admin tables
CREATE TABLE public.admin_audit_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id uuid NOT NULL,
  actor_email text NOT NULL DEFAULT '',
  action text NOT NULL,
  target text NOT NULL DEFAULT '',
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  via_ai boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT ON public.admin_audit_log TO authenticated;
GRANT ALL ON public.admin_audit_log TO service_role;
ALTER TABLE public.admin_audit_log ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Staff read audit log" ON public.admin_audit_log FOR SELECT TO authenticated USING (public.is_staff(auth.uid()));
CREATE POLICY "Staff insert audit log" ON public.admin_audit_log FOR INSERT TO authenticated WITH CHECK (public.is_staff(auth.uid()));

CREATE TABLE public.documents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL,
  kind text NOT NULL DEFAULT 'book',
  source text NOT NULL DEFAULT '',
  license text NOT NULL DEFAULT '',
  content text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'draft',
  created_by uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.documents TO authenticated;
GRANT ALL ON public.documents TO service_role;
ALTER TABLE public.documents ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Staff manage documents" ON public.documents FOR ALL TO authenticated USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));

CREATE TABLE public.verse_revisions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  translation_id text NOT NULL,
  book integer NOT NULL,
  chapter integer NOT NULL,
  verse integer NOT NULL,
  old_text text,
  new_text text NOT NULL,
  reason text NOT NULL DEFAULT '',
  editor_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT ON public.verse_revisions TO authenticated;
GRANT ALL ON public.verse_revisions TO service_role;
ALTER TABLE public.verse_revisions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Staff manage verse_revisions" ON public.verse_revisions FOR ALL TO authenticated USING (public.is_staff(auth.uid())) WITH CHECK (public.is_staff(auth.uid()));

-- 5. RPC Functions
CREATE OR REPLACE FUNCTION public.hidden_builtin_tracks()
RETURNS TABLE (id text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT t.id FROM public.meditation_tracks t WHERE t.builtin = true AND t.active = false
$$;

CREATE OR REPLACE FUNCTION public.search_verses(q text, tr text, lim integer DEFAULT 100)
RETURNS TABLE (book integer, chapter integer, verse integer, text text)
LANGUAGE sql
STABLE
SET search_path = public
AS $$
  SELECT v.book, v.chapter, v.verse, v.text
  FROM public.verses v
  WHERE v.translation_id = tr
    AND v.text ILIKE '%' || q || '%'
  ORDER BY v.book, v.chapter, v.verse
  LIMIT lim
$$;

CREATE OR REPLACE FUNCTION public.strong_book_stats(sid text)
RETURNS TABLE (book integer, n bigint)
LANGUAGE sql
STABLE
SET search_path = public
AS $$
  SELECT vs.book, count(*)::bigint AS n
  FROM public.verse_strongs vs
  WHERE vs.strong_id = sid
  GROUP BY vs.book
  ORDER BY vs.book
$$;

CREATE OR REPLACE FUNCTION public.strong_word_stats(sid text)
RETURNS TABLE (word text, n bigint)
LANGUAGE sql
STABLE
SET search_path = public
AS $$
  SELECT vs.word, count(*)::bigint AS n
  FROM public.verse_strongs vs
  WHERE vs.strong_id = sid
  GROUP BY vs.word
  ORDER BY n DESC, vs.word
  LIMIT 30
$$;

-- ===== sql/0001_harden_rls_and_server_writes.sql =====
CREATE OR REPLACE FUNCTION public.is_staff(_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
  SELECT
    _user_id IS NOT NULL
    AND _user_id = auth.uid()
    AND EXISTS (
      SELECT 1 FROM public.user_roles
      WHERE user_id = _user_id
        AND role IN ('super_admin', 'admin', 'content_manager', 'moderator')
    )
$function$;

DROP POLICY IF EXISTS "Users manage own ai_messages" ON public.ai_messages;
REVOKE INSERT, UPDATE, DELETE ON public.ai_messages FROM authenticated;
GRANT SELECT ON public.ai_messages TO authenticated;
CREATE POLICY "Users read own ai_messages"
  ON public.ai_messages
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

CREATE TABLE IF NOT EXISTS public.ai_rate_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ai_rate_events_user_created_idx
  ON public.ai_rate_events (user_id, created_at DESC);
GRANT ALL ON public.ai_rate_events TO service_role;
ALTER TABLE public.ai_rate_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users manage own quiz_progress" ON public.quiz_progress;
REVOKE INSERT, UPDATE, DELETE ON public.quiz_progress FROM authenticated;
GRANT SELECT ON public.quiz_progress TO authenticated;
CREATE POLICY "Users read own quiz_progress"
  ON public.quiz_progress
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS "Users manage own reading_log" ON public.reading_log;
REVOKE INSERT, UPDATE, DELETE ON public.reading_log FROM authenticated;
GRANT SELECT ON public.reading_log TO authenticated;
CREATE POLICY "Users read own reading_log"
  ON public.reading_log
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS "Public read verses" ON public.verses;
CREATE POLICY "Public read published verses"
  ON public.verses
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.translations t
      WHERE t.id = verses.translation_id AND t.published = true
    )
    OR public.is_staff(auth.uid())
  );

DROP POLICY IF EXISTS "Public read manual_chapters" ON public.manual_chapters;
CREATE POLICY "Public read published manual_chapters"
  ON public.manual_chapters
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.manual_books b
      WHERE b.id = manual_chapters.book_id AND b.published = true
    )
    OR public.is_staff(auth.uid())
  );
-- ===== sql/0002_public_community_aggregates.sql =====
CREATE OR REPLACE FUNCTION public.community_stats_summary(period text DEFAULT 'week')
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  since_day date;
  result jsonb;
BEGIN
  IF period IS NULL OR period NOT IN ('day', 'week', 'month', 'year') THEN
    RAISE EXCEPTION 'Invalid period' USING ERRCODE = '22023';
  END IF;
  since_day := (current_timestamp AT TIME ZONE 'UTC')::date -
    CASE period WHEN 'day' THEN 0 WHEN 'week' THEN 6 WHEN 'month' THEN 29 ELSE 364 END;
  WITH
  reads AS MATERIALIZED (
    SELECT user_id, seconds FROM public.reading_log WHERE day >= since_day LIMIT 50000
  ),
  meds AS MATERIALIZED (
    SELECT user_id, track_id, seconds FROM public.meditation_log WHERE day >= since_day LIMIT 50000
  ),
  quiz_rows AS MATERIALIZED (
    SELECT user_id, data FROM public.quiz_progress
    WHERE (updated_at AT TIME ZONE 'UTC')::date >= since_day LIMIT 5000
  ),
  quiz_values AS (
    SELECT q.user_id, CASE WHEN jsonb_typeof(e.value) = 'number' THEN e.value::text::numeric ELSE NULL END AS score
    FROM quiz_rows q
    CROSS JOIN LATERAL jsonb_each(CASE WHEN jsonb_typeof(q.data) = 'object' THEN q.data ELSE '{}'::jsonb END) e
    WHERE e.key ~ '^([0-9]|1[0-4])-[0-4]$'
  ),
  quizzes AS (
    SELECT user_id, sum(score) AS score, count(*) FILTER (WHERE score >= 5) AS levels
    FROM quiz_values WHERE score BETWEEN 0 AND 6 AND score = trunc(score) GROUP BY user_id
  ),
  readers AS (
    SELECT user_id, sum(least(seconds, 1800)) AS seconds,
      count(*) FILTER (WHERE seconds >= 30) AS chapters FROM reads GROUP BY user_id
  ),
  tracks AS (
    SELECT track_id, sum(seconds) AS seconds FROM meds GROUP BY track_id ORDER BY sum(seconds) DESC, track_id LIMIT 3
  ),
  points AS (
    SELECT user_id, round(seconds / 60.0) + chapters * 2 AS points FROM readers
    UNION ALL SELECT user_id, score FROM quizzes
  ),
  leaders AS (
    SELECT user_id, sum(points) AS points FROM points GROUP BY user_id ORDER BY sum(points) DESC, user_id LIMIT 10
  ),
  quiz_leaders AS (
    SELECT * FROM quizzes WHERE score > 0 ORDER BY score DESC, user_id LIMIT 10
  )
  SELECT jsonb_build_object(
    'reading', jsonb_build_object(
      'chapters', (SELECT count(*) FROM reads),
      'minutes', (SELECT round(coalesce(sum(seconds), 0) / 60.0) FROM reads),
      'readers', (SELECT count(*) FROM readers)),
    'meditation', jsonb_build_object(
      'minutes', (SELECT round(coalesce(sum(seconds), 0) / 60.0) FROM meds),
      'listeners', (SELECT count(DISTINCT user_id) FROM meds),
      'topTracks', coalesce((SELECT jsonb_agg(jsonb_build_object('id', track_id, 'minutes', round(seconds / 60.0)) ORDER BY seconds DESC, track_id) FROM tracks), '[]'::jsonb)),
    'quiz', coalesce((SELECT jsonb_agg(jsonb_build_object(
      'name', '#' || upper(left(replace(user_id::text, '-', ''), 6)), 'score', score, 'levels', levels) ORDER BY score DESC, user_id) FROM quiz_leaders), '[]'::jsonb),
    'top', coalesce((SELECT jsonb_agg(jsonb_build_object(
      'name', '#' || upper(left(replace(user_id::text, '-', ''), 6)), 'points', points) ORDER BY points DESC, user_id) FROM leaders), '[]'::jsonb)
  ) INTO result;
  RETURN result;
END;
$$;
REVOKE ALL ON FUNCTION public.community_stats_summary(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.community_stats_summary(text) TO anon, authenticated, service_role;
COMMENT ON FUNCTION public.community_stats_summary(text) IS 'Public anonymous community aggregates only. Never return private activity rows or full user identifiers; direct activity tables remain protected by owner RLS.';
-- ===== sql/0003_community_stats_top30_and_activity_log.sql =====
CREATE TABLE IF NOT EXISTS public.study_activity_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  day date NOT NULL DEFAULT (current_timestamp AT TIME ZONE 'UTC')::date,
  kind text NOT NULL CHECK (kind IN ('commentary', 'dictionary')),
  count integer NOT NULL DEFAULT 1 CHECK (count > 0 AND count <= 10000),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, day, kind)
);

CREATE INDEX IF NOT EXISTS study_activity_log_day_kind_idx
  ON public.study_activity_log (day, kind);

GRANT SELECT, INSERT, UPDATE ON public.study_activity_log TO authenticated;
GRANT ALL ON public.study_activity_log TO service_role;

ALTER TABLE public.study_activity_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users read own study activity" ON public.study_activity_log;
CREATE POLICY "Users read own study activity"
  ON public.study_activity_log
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users insert own study activity" ON public.study_activity_log;
CREATE POLICY "Users insert own study activity"
  ON public.study_activity_log
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users update own study activity" ON public.study_activity_log;
CREATE POLICY "Users update own study activity"
  ON public.study_activity_log
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE OR REPLACE FUNCTION public.community_stats_summary(period text DEFAULT 'week'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  since_day date;
  result jsonb;
BEGIN
  IF period IS NULL OR period NOT IN ('day', 'week', 'month', 'quarter', 'semester', 'year') THEN
    RAISE EXCEPTION 'Invalid period' USING ERRCODE = '22023';
  END IF;
  since_day := (current_timestamp AT TIME ZONE 'UTC')::date -
    CASE period
      WHEN 'day' THEN 0
      WHEN 'week' THEN 6
      WHEN 'month' THEN 29
      WHEN 'quarter' THEN 89
      WHEN 'semester' THEN 179
      ELSE 364
    END;
  WITH
  reads AS MATERIALIZED (
    SELECT user_id, book, chapter, seconds
    FROM public.reading_log
    WHERE day >= since_day
    LIMIT 100000
  ),
  meds AS MATERIALIZED (
    SELECT user_id, track_id, seconds
    FROM public.meditation_log
    WHERE day >= since_day
    LIMIT 100000
  ),
  hls AS MATERIALIZED (
    SELECT user_id
    FROM public.highlights
    WHERE (created_at AT TIME ZONE 'UTC')::date >= since_day
    LIMIT 100000
  ),
  acts AS MATERIALIZED (
    SELECT user_id, kind, count
    FROM public.study_activity_log
    WHERE day >= since_day
    LIMIT 100000
  ),
  quiz_rows AS MATERIALIZED (
    SELECT user_id, data
    FROM public.quiz_progress
    WHERE (updated_at AT TIME ZONE 'UTC')::date >= since_day
    LIMIT 10000
  ),
  quiz_values AS (
    SELECT q.user_id,
      CASE WHEN jsonb_typeof(e.value) = 'number' THEN e.value::text::numeric ELSE NULL END AS score
    FROM quiz_rows q
    CROSS JOIN LATERAL jsonb_each(CASE WHEN jsonb_typeof(q.data) = 'object' THEN q.data ELSE '{}'::jsonb END) e
    WHERE e.key ~ '^([0-9]|1[0-4])-[0-4]$'
  ),
  quizzes AS (
    SELECT user_id, sum(score)::int AS score, count(*) FILTER (WHERE score >= 5)::int AS levels
    FROM quiz_values
    WHERE score BETWEEN 0 AND 6 AND score = trunc(score)
    GROUP BY user_id
  ),
  readers AS (
    SELECT
      user_id,
      sum(least(seconds, 1800))::int AS seconds,
      count(*) FILTER (WHERE seconds >= 10)::int AS chapters,
      count(DISTINCT book)::int AS books,
      (count(*) FILTER (WHERE seconds >= 10) * 26)::int AS verses,
      count(*) FILTER (WHERE book BETWEEN 1 AND 39)::int AS ot_chapters,
      count(*) FILTER (WHERE book BETWEEN 40 AND 66)::int AS nt_chapters
    FROM reads
    GROUP BY user_id
  ),
  med_users AS (
    SELECT user_id, round(sum(seconds) / 60.0)::int AS minutes
    FROM meds
    GROUP BY user_id
  ),
  hl_users AS (
    SELECT user_id, count(*)::int AS total
    FROM hls
    GROUP BY user_id
  ),
  comm_users AS (
    SELECT user_id, sum(count)::int AS total
    FROM acts
    WHERE kind = 'commentary'
    GROUP BY user_id
  ),
  dict_users AS (
    SELECT user_id, sum(count)::int AS total
    FROM acts
    WHERE kind = 'dictionary'
    GROUP BY user_id
  ),
  tracks AS (
    SELECT track_id, sum(seconds) AS seconds
    FROM meds
    GROUP BY track_id
    ORDER BY sum(seconds) DESC, track_id
    LIMIT 3
  ),
  points AS (
    SELECT user_id, (round(seconds / 60.0) + chapters * 2)::int AS points FROM readers
    UNION ALL SELECT user_id, minutes AS points FROM med_users
    UNION ALL SELECT user_id, total * 2 AS points FROM hl_users
    UNION ALL SELECT user_id, total * 2 AS points FROM comm_users
    UNION ALL SELECT user_id, total * 2 AS points FROM dict_users
    UNION ALL SELECT user_id, score AS points FROM quizzes
  ),
  leaders AS (
    SELECT user_id, sum(points)::int AS points
    FROM points
    GROUP BY user_id
    HAVING sum(points) > 0
    ORDER BY sum(points) DESC, user_id
    LIMIT 30
  ),
  top_readers AS (
    SELECT user_id, chapters, books, verses, round(seconds / 60.0)::int AS minutes
    FROM readers
    WHERE chapters > 0 OR seconds > 0
    ORDER BY chapters DESC, seconds DESC, user_id
    LIMIT 30
  ),
  top_ot AS (
    SELECT user_id, ot_chapters AS chapters
    FROM readers
    WHERE ot_chapters > 0
    ORDER BY ot_chapters DESC, user_id
    LIMIT 30
  ),
  top_nt AS (
    SELECT user_id, nt_chapters AS chapters
    FROM readers
    WHERE nt_chapters > 0
    ORDER BY nt_chapters DESC, user_id
    LIMIT 30
  ),
  top_med AS (
    SELECT user_id, minutes
    FROM med_users
    WHERE minutes > 0
    ORDER BY minutes DESC, user_id
    LIMIT 30
  ),
  top_hl AS (
    SELECT user_id, total
    FROM hl_users
    WHERE total > 0
    ORDER BY total DESC, user_id
    LIMIT 30
  ),
  top_comm AS (
    SELECT user_id, total
    FROM comm_users
    WHERE total > 0
    ORDER BY total DESC, user_id
    LIMIT 30
  ),
  top_dict AS (
    SELECT user_id, total
    FROM dict_users
    WHERE total > 0
    ORDER BY total DESC, user_id
    LIMIT 30
  ),
  quiz_leaders AS (
    SELECT user_id, score, levels
    FROM quizzes
    WHERE score > 0
    ORDER BY score DESC, user_id
    LIMIT 30
  )
  SELECT jsonb_build_object(
    'reading', jsonb_build_object(
      'chapters', (SELECT count(*)::int FROM reads),
      'verses', (SELECT (count(*) * 26)::int FROM reads),
      'books', (SELECT count(DISTINCT book)::int FROM reads),
      'otChapters', (SELECT count(*) FILTER (WHERE book BETWEEN 1 AND 39)::int FROM reads),
      'ntChapters', (SELECT count(*) FILTER (WHERE book BETWEEN 40 AND 66)::int FROM reads),
      'minutes', (SELECT round(coalesce(sum(seconds), 0) / 60.0)::int FROM reads),
      'readers', (SELECT count(*)::int FROM readers)
    ),
    'meditation', jsonb_build_object(
      'minutes', (SELECT round(coalesce(sum(seconds), 0) / 60.0)::int FROM meds),
      'listeners', (SELECT count(DISTINCT user_id)::int FROM meds),
      'topTracks', coalesce((SELECT jsonb_agg(jsonb_build_object('id', track_id, 'minutes', round(seconds / 60.0)::int) ORDER BY seconds DESC, track_id) FROM tracks), '[]'::jsonb)
    ),
    'highlightsTotal', (SELECT count(*)::int FROM hls),
    'commentariesTotal', (SELECT coalesce(sum(count), 0)::int FROM acts WHERE kind = 'commentary'),
    'dictionaryTotal', (SELECT coalesce(sum(count), 0)::int FROM acts WHERE kind = 'dictionary'),
    'quiz', coalesce((SELECT jsonb_agg(jsonb_build_object(
      'name', '#' || upper(left(replace(user_id::text, '-', ''), 6)),
      'score', score, 'levels', levels
    ) ORDER BY score DESC, user_id) FROM quiz_leaders), '[]'::jsonb),
    'top', coalesce((SELECT jsonb_agg(jsonb_build_object(
      'name', '#' || upper(left(replace(user_id::text, '-', ''), 6)),
      'points', points
    ) ORDER BY points DESC, user_id) FROM leaders), '[]'::jsonb),
    'topReaders', coalesce((SELECT jsonb_agg(jsonb_build_object(
      'name', '#' || upper(left(replace(user_id::text, '-', ''), 6)),
      'chapters', chapters, 'books', books, 'verses', verses, 'minutes', minutes
    ) ORDER BY chapters DESC, minutes DESC, user_id) FROM top_readers), '[]'::jsonb),
    'topOldTestament', coalesce((SELECT jsonb_agg(jsonb_build_object(
      'name', '#' || upper(left(replace(user_id::text, '-', ''), 6)),
      'chapters', chapters
    ) ORDER BY chapters DESC, user_id) FROM top_ot), '[]'::jsonb),
    'topNewTestament', coalesce((SELECT jsonb_agg(jsonb_build_object(
      'name', '#' || upper(left(replace(user_id::text, '-', ''), 6)),
      'chapters', chapters
    ) ORDER BY chapters DESC, user_id) FROM top_nt), '[]'::jsonb),
    'topMeditation', coalesce((SELECT jsonb_agg(jsonb_build_object(
      'name', '#' || upper(left(replace(user_id::text, '-', ''), 6)),
      'minutes', minutes
    ) ORDER BY minutes DESC, user_id) FROM top_med), '[]'::jsonb),
    'topHighlighters', coalesce((SELECT jsonb_agg(jsonb_build_object(
      'name', '#' || upper(left(replace(user_id::text, '-', ''), 6)),
      'count', total
    ) ORDER BY total DESC, user_id) FROM top_hl), '[]'::jsonb),
    'topCommentaries', coalesce((SELECT jsonb_agg(jsonb_build_object(
      'name', '#' || upper(left(replace(user_id::text, '-', ''), 6)),
      'count', total
    ) ORDER BY total DESC, user_id) FROM top_comm), '[]'::jsonb),
    'topDictionary', coalesce((SELECT jsonb_agg(jsonb_build_object(
      'name', '#' || upper(left(replace(user_id::text, '-', ''), 6)),
      'count', total
    ) ORDER BY total DESC, user_id) FROM top_dict), '[]'::jsonb)
  ) INTO result;
  RETURN result;
END;
$function$;

-- ===== sql/0004_active_top100_and_offline_activity_receipts.sql =====
DO $migration$ DECLARE definition text; BEGIN SELECT pg_get_functiondef(oid) INTO definition FROM pg_proc WHERE proname='community_stats_summary' AND pronamespace='public'::regnamespace; IF definition IS NULL THEN RAISE EXCEPTION 'Missing summary function'; END IF; EXECUTE replace(definition, 'LIMIT 30', 'LIMIT 100'); END $migration$;
CREATE TABLE public.activity_sync_receipts (user_id uuid NOT NULL, event_id uuid NOT NULL, day date NOT NULL, created_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(user_id,event_id));
GRANT SELECT ON public.activity_sync_receipts TO authenticated;
GRANT ALL ON public.activity_sync_receipts TO service_role;
ALTER TABLE public.activity_sync_receipts ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users read own sync receipts" ON public.activity_sync_receipts FOR SELECT TO authenticated USING (user_id=auth.uid());
CREATE OR REPLACE FUNCTION public.sync_activity_event(event jsonb) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $fn$
DECLARE uid uuid:=auth.uid(); eid uuid; d date; k text; n int; b int; c int; track text; row_id uuid; old_n int; total_n int; rows_n int; allowed int;
BEGIN
 IF uid IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
 eid:=(event->>'id')::uuid; d:=(event->>'day')::date; k:=event->>'kind';
 IF eid IS NULL OR d IS NULL OR d > (now() AT TIME ZONE 'UTC')::date OR d < (now() AT TIME ZONE 'UTC')::date-365 OR k IS NULL OR k NOT IN ('reading','meditation','commentary','dictionary') THEN RAISE EXCEPTION 'Invalid activity'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(uid::text||d::text,0));
 IF EXISTS(SELECT 1 FROM public.activity_sync_receipts WHERE user_id=uid AND event_id=eid) THEN RETURN true; END IF;
 IF k='reading' THEN
   n:=(event->>'seconds')::int; b:=(event->>'book')::int; c:=(event->>'chapter')::int;
   IF n IS NULL OR n NOT BETWEEN 1 AND 600 OR b IS NULL OR b NOT BETWEEN 1 AND 66 OR c IS NULL OR c NOT BETWEEN 1 AND 150 THEN RAISE EXCEPTION 'Invalid reading'; END IF;
   SELECT coalesce(sum(seconds),0), count(*) INTO total_n,rows_n FROM public.reading_log WHERE user_id=uid AND day=d;
   SELECT id,seconds INTO row_id,old_n FROM public.reading_log WHERE user_id=uid AND day=d AND book=b AND chapter=c ORDER BY id LIMIT 1;
   allowed:=greatest(0,least(n,14400-total_n,1800-coalesce(old_n,0)));
   IF row_id IS NOT NULL AND allowed>0 THEN UPDATE public.reading_log SET seconds=seconds+allowed WHERE id=row_id AND user_id=uid;
   ELSIF row_id IS NULL AND rows_n<60 AND allowed>0 THEN INSERT INTO public.reading_log(user_id,day,book,chapter,seconds) VALUES(uid,d,b,c,allowed); END IF;
 ELSIF k='meditation' THEN
   n:=(event->>'seconds')::int; track:=event->>'trackId';
   IF n IS NULL OR n NOT BETWEEN 1 AND 600 OR track IS NULL OR length(track) NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'Invalid listening'; END IF;
   SELECT coalesce(sum(seconds),0) INTO total_n FROM public.meditation_log WHERE user_id=uid AND day=d;
   allowed:=greatest(0,least(n,86400-total_n));
   SELECT id INTO row_id FROM public.meditation_log WHERE user_id=uid AND day=d AND track_id=track ORDER BY id LIMIT 1;
   IF row_id IS NOT NULL AND allowed>0 THEN UPDATE public.meditation_log SET seconds=seconds+allowed WHERE id=row_id AND user_id=uid;
   ELSIF allowed>0 THEN INSERT INTO public.meditation_log(user_id,day,track_id,seconds) VALUES(uid,d,track,allowed); END IF;
 ELSE
   n:=(event->>'delta')::int;
   IF n IS NULL OR n NOT BETWEEN 1 AND 20 THEN RAISE EXCEPTION 'Invalid consultation'; END IF;
   INSERT INTO public.study_activity_log(user_id,day,kind,count) VALUES(uid,d,k,n) ON CONFLICT(user_id,day,kind) DO UPDATE SET count=least(500,public.study_activity_log.count+excluded.count),updated_at=now();
 END IF;
 INSERT INTO public.activity_sync_receipts(user_id,event_id,day) VALUES(uid,eid,d);
 RETURN true;
END $fn$;
REVOKE ALL ON FUNCTION public.sync_activity_event(jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.sync_activity_event(jsonb) TO authenticated;
CREATE INDEX IF NOT EXISTS reading_log_user_day_idx ON public.reading_log(user_id,day);
CREATE INDEX IF NOT EXISTS meditation_log_user_day_idx ON public.meditation_log(user_id,day);
-- ===== sql/0005_projection_remote_sessions.sql =====
CREATE TABLE public.projection_sessions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 owner_id uuid NOT NULL,
 viewer_id uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
 code text NOT NULL UNIQUE,
 frame jsonb NOT NULL,
 revision bigint NOT NULL DEFAULT 1,
 active boolean NOT NULL DEFAULT true,
 updated_at timestamptz NOT NULL DEFAULT now(),
 expires_at timestamptz NOT NULL DEFAULT (now() + interval '12 hours')
);
GRANT SELECT ON public.projection_sessions TO authenticated;
GRANT ALL ON public.projection_sessions TO service_role;
ALTER TABLE public.projection_sessions ENABLE ROW LEVEL SECURITY;
CREATE POLICY projection_owner_read ON public.projection_sessions FOR SELECT TO authenticated USING (owner_id = auth.uid());
CREATE INDEX projection_sessions_owner ON public.projection_sessions(owner_id);

CREATE FUNCTION public.start_projection_session(p_frame jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE s public.projection_sessions; uid uuid := auth.uid(); short_code text;
BEGIN
 IF uid IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
 IF jsonb_typeof(p_frame) IS DISTINCT FROM 'object' OR octet_length(p_frame::text) > 64000 THEN RAISE EXCEPTION 'Invalid frame'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(uid::text, 0));
 UPDATE public.projection_sessions SET active = false WHERE owner_id = uid AND active;
 LOOP
  short_code := 'LGT-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));
  BEGIN
   INSERT INTO public.projection_sessions(owner_id, code, frame) VALUES (uid, short_code, p_frame) RETURNING * INTO s;
   EXIT;
  EXCEPTION WHEN unique_violation THEN NULL;
  END;
 END LOOP;
 RETURN jsonb_build_object('id', s.id, 'viewerId', s.viewer_id, 'code', s.code, 'expiresAt', s.expires_at);
END $$;
REVOKE ALL ON FUNCTION public.start_projection_session(jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_projection_session(jsonb) TO authenticated;

CREATE FUNCTION public.publish_projection_frame(p_id uuid, p_frame jsonb) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
 IF jsonb_typeof(p_frame) IS DISTINCT FROM 'object' OR octet_length(p_frame::text) > 64000 THEN RAISE EXCEPTION 'Invalid frame'; END IF;
 UPDATE public.projection_sessions SET frame = p_frame, updated_at = now(), revision = revision + CASE WHEN frame IS DISTINCT FROM p_frame THEN 1 ELSE 0 END
 WHERE id = p_id AND owner_id = auth.uid() AND active AND expires_at > now();
 RETURN FOUND;
END $$;
REVOKE ALL ON FUNCTION public.publish_projection_frame(uuid,jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.publish_projection_frame(uuid,jsonb) TO authenticated;

CREATE FUNCTION public.stop_projection_session(p_id uuid) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 UPDATE public.projection_sessions SET active = false, updated_at = now() WHERE id = p_id AND owner_id = auth.uid() AND active;
 RETURN FOUND;
END $$;
REVOKE ALL ON FUNCTION public.stop_projection_session(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.stop_projection_session(uuid) TO authenticated;

CREATE FUNCTION public.read_projection_session(p_key text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE s public.projection_sessions;
BEGIN
 IF length(p_key) > 50 THEN RETURN NULL; END IF;
 SELECT * INTO s FROM public.projection_sessions WHERE viewer_id::text = lower(p_key) OR code = upper(regexp_replace(p_key, '\s', '', 'g')) LIMIT 1;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF NOT s.active OR s.expires_at <= now() THEN RETURN jsonb_build_object('status', 'ended'); END IF;
 RETURN jsonb_build_object('status', 'live', 'viewerId', s.viewer_id, 'frame', s.frame, 'revision', s.revision, 'updatedAt', s.updated_at);
END $$;
REVOKE ALL ON FUNCTION public.read_projection_session(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.read_projection_session(text) TO anon, authenticated;

-- ===== sql/0006_add_hymn_audio_url.sql =====
ALTER TABLE public.manual_chapters ADD COLUMN IF NOT EXISTS audio_url text;
-- ===== sql/0007_live_rooms.sql =====
CREATE TABLE public.live_rooms (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL,
  title text NOT NULL,
  code text NOT NULL UNIQUE,
  status text NOT NULL DEFAULT 'preparing' CHECK (status IN ('preparing','live','ended')),
  listed boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX live_rooms_owner_idx ON public.live_rooms(owner_id);
CREATE INDEX live_rooms_status_idx ON public.live_rooms(status);

CREATE TABLE public.live_members (
  room_id uuid NOT NULL REFERENCES public.live_rooms(id) ON DELETE CASCADE,
  user_id uuid NOT NULL,
  role text NOT NULL DEFAULT 'viewer' CHECK (role IN ('viewer','regie')),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','denied')),
  via text NOT NULL DEFAULT 'request' CHECK (via IN ('code','request','invite')),
  display_name text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (room_id, user_id)
);
CREATE INDEX live_members_user_idx ON public.live_members(user_id);

GRANT SELECT ON public.live_rooms TO authenticated;
GRANT SELECT ON public.live_members TO authenticated;
GRANT ALL ON public.live_rooms TO service_role;
GRANT ALL ON public.live_members TO service_role;
ALTER TABLE public.live_rooms ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.live_members ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.is_live_owner(_room uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM live_rooms WHERE id = _room AND owner_id = auth.uid())
$$;
CREATE OR REPLACE FUNCTION public.is_live_member(_room uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM live_members WHERE room_id = _room AND user_id = auth.uid() AND status = 'approved')
$$;
REVOKE EXECUTE ON FUNCTION public.is_live_owner(uuid), public.is_live_member(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.is_live_owner(uuid), public.is_live_member(uuid) TO authenticated;

CREATE POLICY "Owner or approved members read room" ON public.live_rooms FOR SELECT TO authenticated
  USING (owner_id = auth.uid() OR public.is_live_member(id));
CREATE POLICY "Own row or room owner reads members" ON public.live_members FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_live_owner(room_id));

CREATE OR REPLACE FUNCTION public.create_live_room(p_title text, p_listed boolean DEFAULT true) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_code text; v_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'auth required'; END IF;
  IF length(trim(coalesce(p_title,''))) NOT BETWEEN 1 AND 120 THEN RAISE EXCEPTION 'invalid title'; END IF;
  LOOP
    v_code := 'LGT-' || upper(substr(encode(gen_random_bytes(4),'hex'),1,6));
    EXIT WHEN NOT EXISTS (SELECT 1 FROM live_rooms WHERE code = v_code);
  END LOOP;
  INSERT INTO live_rooms(owner_id,title,code,listed) VALUES (auth.uid(), trim(p_title), v_code, coalesce(p_listed,true)) RETURNING id INTO v_id;
  RETURN jsonb_build_object('id', v_id, 'code', v_code);
END $$;

CREATE OR REPLACE FUNCTION public.set_live_status(p_room uuid, p_status text) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF p_status NOT IN ('preparing','live','ended') THEN RAISE EXCEPTION 'invalid status'; END IF;
  UPDATE live_rooms SET status = p_status, updated_at = now() WHERE id = p_room AND owner_id = auth.uid();
  RETURN FOUND;
END $$;

CREATE OR REPLACE FUNCTION public.join_live_by_code(p_code text, p_name text DEFAULT '') RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'auth required'; END IF;
  SELECT id INTO v_id FROM live_rooms WHERE code = upper(trim(p_code)) AND status <> 'ended';
  IF v_id IS NULL THEN RETURN NULL; END IF;
  INSERT INTO live_members(room_id,user_id,status,via,display_name) VALUES (v_id, auth.uid(), 'approved', 'code', left(coalesce(p_name,''),80))
  ON CONFLICT (room_id,user_id) DO UPDATE SET status = 'approved', via = 'code';
  RETURN v_id;
END $$;

CREATE OR REPLACE FUNCTION public.list_open_lives() RETURNS TABLE(id uuid, title text, status text, created_at timestamptz, my_status text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT r.id, r.title, r.status, r.created_at, m.status
  FROM live_rooms r LEFT JOIN live_members m ON m.room_id = r.id AND m.user_id = auth.uid()
  WHERE r.listed AND r.status = 'live' AND r.owner_id <> auth.uid()
  ORDER BY r.created_at DESC LIMIT 50
$$;

CREATE OR REPLACE FUNCTION public.request_live_access(p_room uuid, p_name text DEFAULT '') RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_status text;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'auth required'; END IF;
  IF NOT EXISTS (SELECT 1 FROM live_rooms WHERE id = p_room AND listed AND status = 'live') THEN RAISE EXCEPTION 'not available'; END IF;
  INSERT INTO live_members(room_id,user_id,status,via,display_name) VALUES (p_room, auth.uid(), 'pending', 'request', left(coalesce(p_name,''),80))
  ON CONFLICT (room_id,user_id) DO NOTHING;
  SELECT status INTO v_status FROM live_members WHERE room_id = p_room AND user_id = auth.uid();
  RETURN v_status;
END $$;

CREATE OR REPLACE FUNCTION public.decide_live_member(p_room uuid, p_user uuid, p_status text, p_role text DEFAULT 'viewer') RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_live_owner(p_room) THEN RAISE EXCEPTION 'forbidden'; END IF;
  IF p_status NOT IN ('approved','denied') OR p_role NOT IN ('viewer','regie') THEN RAISE EXCEPTION 'invalid'; END IF;
  UPDATE live_members SET status = p_status, role = p_role WHERE room_id = p_room AND user_id = p_user;
  RETURN FOUND;
END $$;

REVOKE EXECUTE ON FUNCTION public.create_live_room(text,boolean), public.set_live_status(uuid,text), public.join_live_by_code(text,text), public.list_open_lives(), public.request_live_access(uuid,text), public.decide_live_member(uuid,uuid,text,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.create_live_room(text,boolean), public.set_live_status(uuid,text), public.join_live_by_code(text,text), public.list_open_lives(), public.request_live_access(uuid,text), public.decide_live_member(uuid,uuid,text,text) TO authenticated;
-- ===== sql/0008_fix_live_room_random_bytes_schema.sql =====
CREATE OR REPLACE FUNCTION public.create_live_room(p_title text, p_listed boolean DEFAULT true) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_code text; v_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'auth required'; END IF;
  IF length(trim(coalesce(p_title,''))) NOT BETWEEN 1 AND 120 THEN RAISE EXCEPTION 'invalid title'; END IF;
  LOOP
    v_code := 'LGT-' || upper(substr(encode(extensions.gen_random_bytes(4),'hex'),1,6));
    EXIT WHEN NOT EXISTS (SELECT 1 FROM live_rooms WHERE code = v_code);
  END LOOP;
  INSERT INTO live_rooms(owner_id,title,code,listed) VALUES (auth.uid(), trim(p_title), v_code, coalesce(p_listed,true)) RETURNING id INTO v_id;
  RETURN jsonb_build_object('id', v_id, 'code', v_code);
END $$;

REVOKE EXECUTE ON FUNCTION public.create_live_room(text,boolean) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.create_live_room(text,boolean) TO authenticated;
-- ===== sql/0009_live_video_peer_connections.sql =====
CREATE TABLE public.live_video_peers (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 room_id uuid NOT NULL REFERENCES public.live_rooms(id) ON DELETE CASCADE,
 viewer_id uuid NOT NULL,
 offer jsonb,
 answer jsonb,
 created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON public.live_video_peers TO authenticated;
GRANT ALL ON public.live_video_peers TO service_role;
ALTER TABLE public.live_video_peers ENABLE ROW LEVEL SECURITY;
CREATE INDEX live_video_peers_room_created_idx ON public.live_video_peers(room_id, created_at DESC);
CREATE INDEX live_video_peers_viewer_idx ON public.live_video_peers(viewer_id);
CREATE POLICY "Video participants read their connection" ON public.live_video_peers FOR SELECT TO authenticated USING (
 (viewer_id = (select auth.uid()) OR public.is_live_owner(room_id))
 AND EXISTS (SELECT 1 FROM public.live_rooms r WHERE r.id = room_id AND r.status <> 'ended')
);
CREATE OR REPLACE FUNCTION public.begin_live_video(p_room uuid) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.is_live_member(p_room) THEN RAISE EXCEPTION 'forbidden'; END IF;
 IF NOT EXISTS (SELECT 1 FROM public.live_rooms WHERE id = p_room AND status <> 'ended' AND owner_id <> auth.uid()) THEN RAISE EXCEPTION 'not available'; END IF;
 DELETE FROM public.live_video_peers WHERE room_id = p_room AND viewer_id = auth.uid();
 INSERT INTO public.live_video_peers(room_id,viewer_id) VALUES(p_room,auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $$;
CREATE OR REPLACE FUNCTION public.write_live_video(p_peer uuid, p_description jsonb) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_peer public.live_video_peers; v_owner uuid;
BEGIN
 SELECT p.* INTO v_peer FROM public.live_video_peers p JOIN public.live_rooms r ON r.id=p.room_id WHERE p.id=p_peer AND r.status <> 'ended';
 IF NOT FOUND OR auth.uid() IS NULL THEN RAISE EXCEPTION 'not available'; END IF;
 SELECT owner_id INTO v_owner FROM public.live_rooms WHERE id=v_peer.room_id;
 IF NOT public.is_live_member(v_peer.room_id) AND auth.uid() <> v_owner THEN RAISE EXCEPTION 'forbidden'; END IF;
 IF NOT EXISTS (SELECT 1 FROM public.live_members WHERE room_id=v_peer.room_id AND user_id=v_peer.viewer_id AND status='approved') THEN RAISE EXCEPTION 'forbidden'; END IF;
 IF jsonb_typeof(p_description) <> 'object' OR coalesce(length(p_description->>'sdp'),0) NOT BETWEEN 1 AND 65536 THEN RAISE EXCEPTION 'invalid description'; END IF;
 IF auth.uid() = v_owner AND p_description->>'type' = 'offer' AND v_peer.offer IS NULL THEN
  UPDATE public.live_video_peers SET offer=p_description WHERE id=p_peer;
 ELSIF auth.uid() = v_peer.viewer_id AND p_description->>'type' = 'answer' AND v_peer.offer IS NOT NULL AND v_peer.answer IS NULL THEN
  UPDATE public.live_video_peers SET answer=p_description WHERE id=p_peer;
 ELSE RAISE EXCEPTION 'forbidden'; END IF;
 RETURN true;
END $$;
CREATE OR REPLACE FUNCTION public.close_live_video(p_peer uuid) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
 DELETE FROM public.live_video_peers WHERE id=p_peer AND (viewer_id=auth.uid() OR public.is_live_owner(room_id));
 RETURN FOUND;
END $$;
REVOKE EXECUTE ON FUNCTION public.begin_live_video(uuid), public.write_live_video(uuid,jsonb), public.close_live_video(uuid) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.begin_live_video(uuid), public.write_live_video(uuid,jsonb), public.close_live_video(uuid) TO authenticated;
-- ===== sql/0010_live_chat_and_audience.sql =====
CREATE POLICY "Approved members read room members" ON public.live_members FOR SELECT TO authenticated
  USING (status = 'approved' AND public.is_live_member(room_id));

CREATE TABLE public.live_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id uuid NOT NULL REFERENCES public.live_rooms(id) ON DELETE CASCADE,
  user_id uuid NOT NULL DEFAULT auth.uid(),
  display_name text NOT NULL DEFAULT '' CHECK (char_length(display_name) <= 80),
  body text NOT NULL CHECK (char_length(btrim(body)) BETWEEN 1 AND 500),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX live_messages_room_idx ON public.live_messages(room_id, created_at);
GRANT SELECT, INSERT ON public.live_messages TO authenticated;
GRANT ALL ON public.live_messages TO service_role;
ALTER TABLE public.live_messages ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Room participants read chat" ON public.live_messages FOR SELECT TO authenticated
  USING (public.is_live_owner(room_id) OR public.is_live_member(room_id));
CREATE POLICY "Room participants write own chat" ON public.live_messages FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid() AND (public.is_live_owner(room_id) OR public.is_live_member(room_id)));

ALTER PUBLICATION supabase_realtime ADD TABLE public.live_messages;
ALTER PUBLICATION supabase_realtime ADD TABLE public.live_members;
-- ===== sql/0011_fix_live_chat_and_audience.sql =====
DROP POLICY IF EXISTS "Approved members read room members" ON public.live_members;
DROP POLICY IF EXISTS "Own row or room owner reads members" ON public.live_members;
CREATE POLICY "Participants read room members" ON public.live_members FOR SELECT TO authenticated
  USING (user_id = (select auth.uid()) OR (select public.is_live_owner(room_id)) OR (status = 'approved' AND (select public.is_live_member(room_id))));

DROP POLICY IF EXISTS "Room participants read chat" ON public.live_messages;
DROP POLICY IF EXISTS "Room participants write own chat" ON public.live_messages;
CREATE POLICY "Room participants read chat" ON public.live_messages FOR SELECT TO authenticated
  USING ((select public.is_live_owner(room_id)) OR (select public.is_live_member(room_id)));
CREATE POLICY "Room participants write own chat" ON public.live_messages FOR INSERT TO authenticated
  WITH CHECK (user_id = (select auth.uid()) AND ((select public.is_live_owner(room_id)) OR (select public.is_live_member(room_id))));

UPDATE public.live_members SET display_name = split_part(display_name, '@', 1) WHERE display_name LIKE '%@%';

CREATE OR REPLACE FUNCTION public.join_live_by_code(p_code text, p_name text DEFAULT '') RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id uuid; v_name text := left(split_part(btrim(coalesce(p_name,'')), '@', 1), 80);
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'auth required'; END IF;
  SELECT id INTO v_id FROM live_rooms WHERE code = upper(trim(p_code)) AND status <> 'ended';
  IF v_id IS NULL THEN RETURN NULL; END IF;
  INSERT INTO live_members(room_id,user_id,status,via,display_name) VALUES (v_id, auth.uid(), 'approved', 'code', v_name)
  ON CONFLICT (room_id,user_id) DO UPDATE SET status = 'approved', via = 'code',
    display_name = CASE WHEN EXCLUDED.display_name <> '' THEN EXCLUDED.display_name ELSE live_members.display_name END;
  RETURN v_id;
END $$;
REVOKE EXECUTE ON FUNCTION public.join_live_by_code(text,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.join_live_by_code(text,text) TO authenticated;
-- ===== sql/0012_live_access_revocation.sql =====
CREATE OR REPLACE FUNCTION public.decide_live_member(p_room uuid, p_user uuid, p_status text, p_role text DEFAULT 'viewer') RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_live_owner(p_room) THEN RAISE EXCEPTION 'forbidden'; END IF;
  IF p_status NOT IN ('approved','denied') OR p_role NOT IN ('viewer','regie') THEN RAISE EXCEPTION 'invalid'; END IF;
  UPDATE live_members SET status = p_status, role = p_role WHERE room_id = p_room AND user_id = p_user;
  IF p_status = 'denied' THEN
    DELETE FROM live_video_peers WHERE room_id = p_room AND viewer_id = p_user;
  END IF;
  RETURN FOUND;
END $$;

CREATE OR REPLACE FUNCTION public.join_live_by_code(p_code text, p_name text DEFAULT '') RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id uuid; v_name text := left(split_part(btrim(coalesce(p_name,'')), '@', 1), 80); v_status text;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'auth required'; END IF;
  SELECT id INTO v_id FROM live_rooms WHERE code = upper(trim(p_code)) AND status <> 'ended';
  IF v_id IS NULL THEN RETURN NULL; END IF;
  SELECT status INTO v_status FROM live_members WHERE room_id = v_id AND user_id = auth.uid();
  IF v_status = 'denied' THEN RETURN NULL; END IF;
  INSERT INTO live_members(room_id,user_id,status,via,display_name) VALUES (v_id, auth.uid(), 'approved', 'code', v_name)
  ON CONFLICT (room_id,user_id) DO UPDATE SET status = 'approved', via = 'code',
    display_name = CASE WHEN EXCLUDED.display_name <> '' THEN EXCLUDED.display_name ELSE live_members.display_name END
  WHERE live_members.status <> 'denied';
  RETURN v_id;
END $$;
REVOKE EXECUTE ON FUNCTION public.join_live_by_code(text,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.join_live_by_code(text,text) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.decide_live_member(uuid,uuid,text,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.decide_live_member(uuid,uuid,text,text) TO authenticated;

DELETE FROM public.live_video_peers p WHERE NOT EXISTS (
  SELECT 1 FROM public.live_members m WHERE m.room_id = p.room_id AND m.user_id = p.viewer_id AND m.status = 'approved');

DROP POLICY IF EXISTS "Video participants read their connection" ON public.live_video_peers;
CREATE POLICY "Video participants read their connection" ON public.live_video_peers FOR SELECT TO authenticated USING (
 ((viewer_id = (select auth.uid()) AND public.is_live_member(room_id)) OR public.is_live_owner(room_id))
 AND EXISTS (SELECT 1 FROM public.live_rooms r WHERE r.id = room_id AND r.status <> 'ended')
);
-- ===== sql/0013_rename_live_room.sql =====
CREATE OR REPLACE FUNCTION public.rename_live_room(p_room uuid, p_title text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_title text := left(btrim(coalesce(p_title,'')), 80);
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'auth required'; END IF;
  IF v_title = '' THEN RETURN false; END IF;
  UPDATE live_rooms SET title = v_title, updated_at = now() WHERE id = p_room AND owner_id = auth.uid();
  RETURN FOUND;
END $$;
REVOKE ALL ON FUNCTION public.rename_live_room(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rename_live_room(uuid, text) TO authenticated;
-- ===== sql/0014_live_remote_regie.sql =====
CREATE TABLE public.live_control (
  room_id uuid PRIMARY KEY REFERENCES public.live_rooms(id) ON DELETE CASCADE,
  preview jsonb,
  program jsonb,
  version integer NOT NULL DEFAULT 0,
  updated_by uuid,
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON public.live_control TO authenticated;
GRANT ALL ON public.live_control TO service_role;
ALTER TABLE public.live_control ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.is_live_regie(_room uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM live_members WHERE room_id = _room AND user_id = auth.uid() AND status = 'approved' AND role = 'regie')
$$;
REVOKE EXECUTE ON FUNCTION public.is_live_regie(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.is_live_regie(uuid) TO authenticated;

CREATE POLICY "Owner or regie read control" ON public.live_control FOR SELECT TO authenticated
  USING (public.is_live_owner(room_id) OR public.is_live_regie(room_id));

CREATE OR REPLACE FUNCTION public.push_live_control(p_room uuid, p_preview jsonb, p_program jsonb) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v integer;
BEGIN
  IF NOT (public.is_live_owner(p_room) OR public.is_live_regie(p_room)) THEN RAISE EXCEPTION 'forbidden'; END IF;
  IF octet_length(coalesce(p_preview::text,'')) + octet_length(coalesce(p_program::text,'')) > 200000 THEN RAISE EXCEPTION 'too large'; END IF;
  INSERT INTO live_control(room_id, preview, program, version, updated_by, updated_at)
  VALUES (p_room, p_preview, p_program, 1, auth.uid(), now())
  ON CONFLICT (room_id) DO UPDATE SET preview = EXCLUDED.preview, program = EXCLUDED.program,
    version = live_control.version + 1, updated_by = auth.uid(), updated_at = now()
  RETURNING version INTO v;
  RETURN v;
END $$;

CREATE OR REPLACE FUNCTION public.set_live_regie(p_room uuid, p_user uuid, p_on boolean) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_live_owner(p_room) THEN RAISE EXCEPTION 'forbidden'; END IF;
  UPDATE live_members SET role = CASE WHEN p_on THEN 'regie' ELSE 'viewer' END
  WHERE room_id = p_room AND user_id = p_user AND status = 'approved';
  RETURN FOUND;
END $$;

REVOKE EXECUTE ON FUNCTION public.push_live_control(uuid,jsonb,jsonb), public.set_live_regie(uuid,uuid,boolean) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.push_live_control(uuid,jsonb,jsonb), public.set_live_regie(uuid,uuid,boolean) TO authenticated;
-- ===== sql/0015_persist_live_standby.sql =====
ALTER TABLE public.live_rooms ADD COLUMN standby jsonb;
CREATE OR REPLACE FUNCTION public.save_live_standby(p_room uuid, p_standby jsonb) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.is_live_owner(p_room) THEN RAISE EXCEPTION 'forbidden'; END IF;
 IF jsonb_typeof(p_standby) IS DISTINCT FROM 'object' OR jsonb_typeof(p_standby->'scene') IS DISTINCT FROM 'object' OR jsonb_typeof(p_standby->'scene'->'settings') IS DISTINCT FROM 'object' OR octet_length(p_standby::text)>64000 OR length(coalesce(p_standby->'scene'->>'text',''))>600 THEN RAISE EXCEPTION 'invalid visual'; END IF;
 IF coalesce(p_standby->>'imagePath','') <> '' AND split_part(p_standby->>'imagePath','/',1) <> auth.uid()::text THEN RAISE EXCEPTION 'forbidden image'; END IF;
 IF coalesce(p_standby->'scene'->'settings'->>'bgUrl','') ~ '^(data:|blob:)' THEN RAISE EXCEPTION 'image must use storage'; END IF;
 UPDATE public.live_rooms SET standby=p_standby, updated_at=now() WHERE id=p_room AND owner_id=auth.uid();
 RETURN FOUND;
END $$;
REVOKE ALL ON FUNCTION public.save_live_standby(uuid,jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_live_standby(uuid,jsonb) TO authenticated;
CREATE POLICY "Owners read live visuals" ON storage.objects FOR SELECT TO authenticated USING (bucket_id='live-visuals' AND (storage.foldername(name))[1]=(SELECT auth.uid())::text);
CREATE POLICY "Owners upload live visuals" ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id='live-visuals' AND (storage.foldername(name))[1]=(SELECT auth.uid())::text);
CREATE POLICY "Owners delete live visuals" ON storage.objects FOR DELETE TO authenticated USING (bucket_id='live-visuals' AND (storage.foldername(name))[1]=(SELECT auth.uid())::text);
-- ===== sql/0016_live_active_audience.sql =====
CREATE TABLE public.live_presence (session_id uuid PRIMARY KEY, room_id uuid NOT NULL REFERENCES public.live_rooms(id) ON DELETE CASCADE, user_id uuid NOT NULL, seen_at timestamptz NOT NULL DEFAULT now());
ALTER TABLE public.live_presence ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.live_presence FROM anon, authenticated;
CREATE INDEX live_presence_room_seen ON public.live_presence(room_id, seen_at);
CREATE OR REPLACE FUNCTION public.touch_live_presence(p_room uuid, p_session uuid, p_leave boolean DEFAULT false) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF auth.uid() IS NULL THEN RETURN false; END IF;
 IF p_leave THEN DELETE FROM public.live_presence WHERE session_id=p_session AND user_id=auth.uid() AND room_id=p_room; RETURN true; END IF;
 IF NOT public.is_live_member(p_room) OR public.is_live_owner(p_room) THEN RETURN false; END IF;
 DELETE FROM public.live_presence WHERE room_id=p_room AND seen_at < now()-interval '45 seconds';
 INSERT INTO public.live_presence(session_id,room_id,user_id,seen_at) VALUES(p_session,p_room,auth.uid(),now()) ON CONFLICT(session_id) DO UPDATE SET seen_at=now() WHERE live_presence.user_id=auth.uid() AND live_presence.room_id=p_room;
 RETURN FOUND;
END $$;
CREATE OR REPLACE FUNCTION public.current_live_audience(p_room uuid) RETURNS TABLE(user_id uuid,display_name text,role text) LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT m.user_id,m.display_name,m.role FROM public.live_members m JOIN public.live_rooms r ON r.id=m.room_id
 WHERE m.room_id=p_room AND r.status='live' AND m.status='approved' AND m.user_id<>r.owner_id
 AND (public.is_live_owner(p_room) OR public.is_live_member(p_room))
 AND EXISTS(SELECT 1 FROM public.live_presence p WHERE p.room_id=m.room_id AND p.user_id=m.user_id AND p.seen_at>now()-interval '30 seconds') ORDER BY m.created_at;
$$;
REVOKE ALL ON FUNCTION public.touch_live_presence(uuid,uuid,boolean),public.current_live_audience(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.touch_live_presence(uuid,uuid,boolean),public.current_live_audience(uuid) TO authenticated;
-- ===== sql/0017_live_messages_avatar.sql =====
ALTER TABLE public.live_messages ADD COLUMN IF NOT EXISTS avatar_url text;
ALTER TABLE public.live_messages ADD CONSTRAINT live_messages_avatar_url_check CHECK (avatar_url IS NULL OR (length(avatar_url) <= 1000 AND avatar_url ~ '^https://'));
-- ===== sql/0018_close_live_chat_when_off_air.sql =====
CREATE OR REPLACE FUNCTION public.set_live_status(p_room uuid, p_status text) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO public AS $function$
DECLARE next_status text;
BEGIN
 IF p_status NOT IN ('preparing','live','ended') THEN RAISE EXCEPTION 'invalid status'; END IF;
 SELECT CASE WHEN status='live' AND p_status='preparing' THEN 'ended' ELSE p_status END INTO next_status FROM public.live_rooms WHERE id=p_room AND owner_id=auth.uid() AND status<>'ended' FOR UPDATE;
 IF NOT FOUND THEN RETURN false; END IF;
 UPDATE public.live_rooms SET status=next_status,updated_at=now() WHERE id=p_room AND owner_id=auth.uid();
 RETURN true;
END $function$;
ALTER POLICY "Room participants read chat" ON public.live_messages USING ((public.is_live_owner(room_id) OR public.is_live_member(room_id)) AND EXISTS (SELECT 1 FROM public.live_rooms r WHERE r.id=room_id AND r.status='live'));
ALTER POLICY "Room participants write own chat" ON public.live_messages WITH CHECK (user_id=auth.uid() AND (public.is_live_owner(room_id) OR public.is_live_member(room_id)) AND EXISTS (SELECT 1 FROM public.live_rooms r WHERE r.id=room_id AND r.status='live'));
-- ===== sql/0019_group_calls.sql =====
CREATE TABLE public.call_rooms (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL,
  title text NOT NULL,
  code text NOT NULL UNIQUE,
  status text NOT NULL DEFAULT 'open',
  listed boolean NOT NULL DEFAULT true,
  muted_all boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  ended_at timestamptz
);
CREATE INDEX call_rooms_status_idx ON public.call_rooms (status, created_at DESC);
CREATE INDEX call_rooms_owner_idx ON public.call_rooms (owner_id);

CREATE TABLE public.call_participants (
  room_id uuid NOT NULL REFERENCES public.call_rooms(id) ON DELETE CASCADE,
  user_id uuid NOT NULL,
  session uuid NOT NULL DEFAULT gen_random_uuid(),
  display_name text NOT NULL,
  avatar_url text,
  role text NOT NULL DEFAULT 'member',
  mic_on boolean NOT NULL DEFAULT false,
  can_speak boolean NOT NULL DEFAULT false,
  hand_raised_at timestamptz,
  joined_at timestamptz NOT NULL DEFAULT now(),
  seen_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (room_id, user_id)
);
CREATE INDEX call_participants_seen_idx ON public.call_participants (room_id, seen_at);

CREATE TABLE public.call_signals (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  room_id uuid NOT NULL REFERENCES public.call_rooms(id) ON DELETE CASCADE,
  from_user uuid NOT NULL,
  to_user uuid NOT NULL,
  kind text NOT NULL,
  payload jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX call_signals_inbox_idx ON public.call_signals (room_id, to_user, id);

GRANT ALL ON public.call_rooms, public.call_participants, public.call_signals TO service_role;
ALTER TABLE public.call_rooms ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.call_participants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.call_signals ENABLE ROW LEVEL SECURITY;

CREATE FUNCTION public.create_call_room(p_title text, p_listed boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_code text; v_id uuid; v_title text := left(btrim(coalesce(p_title, '')), 80);
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  IF v_title = '' THEN RAISE EXCEPTION 'title_required'; END IF;
  UPDATE call_rooms SET status = 'ended', ended_at = now() WHERE owner_id = v_uid AND status = 'open';
  LOOP
    v_code := upper(substr(md5(gen_random_uuid()::text), 1, 6));
    EXIT WHEN NOT EXISTS (SELECT 1 FROM call_rooms WHERE code = v_code);
  END LOOP;
  INSERT INTO call_rooms (owner_id, title, code, listed) VALUES (v_uid, v_title, v_code, coalesce(p_listed, true)) RETURNING id INTO v_id;
  RETURN jsonb_build_object('id', v_id, 'code', v_code);
END $$;

CREATE FUNCTION public.join_call(p_code text, p_name text, p_avatar text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_room call_rooms; v_name text := left(btrim(coalesce(p_name, '')), 80); v_avatar text := nullif(left(coalesce(p_avatar, ''), 500), '');
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  SELECT * INTO v_room FROM call_rooms WHERE code = upper(btrim(coalesce(p_code, ''))) AND status = 'open';
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF v_avatar IS NOT NULL AND v_avatar !~ '^https://' THEN v_avatar := NULL; END IF;
  IF (SELECT count(*) FROM call_participants WHERE room_id = v_room.id AND user_id <> v_uid AND seen_at > now() - interval '12 seconds') >= 30 THEN
    RAISE EXCEPTION 'call_full';
  END IF;
  INSERT INTO call_participants (room_id, user_id, display_name, avatar_url, role)
  VALUES (v_room.id, v_uid, coalesce(nullif(v_name, ''), 'Fidèle'), v_avatar, CASE WHEN v_room.owner_id = v_uid THEN 'host' ELSE 'member' END)
  ON CONFLICT (room_id, user_id) DO UPDATE SET display_name = EXCLUDED.display_name, avatar_url = EXCLUDED.avatar_url,
    session = gen_random_uuid(), mic_on = false, can_speak = false, hand_raised_at = NULL, seen_at = now();
  DELETE FROM call_signals WHERE room_id = v_room.id AND (to_user = v_uid OR from_user = v_uid);
  RETURN v_room.id;
END $$;

CREATE FUNCTION public.call_sync(p_room uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_room call_rooms; v_signals jsonb; v_people jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  SELECT * INTO v_room FROM call_rooms WHERE id = p_room;
  IF NOT FOUND THEN RETURN NULL; END IF;
  UPDATE call_participants SET seen_at = now() WHERE room_id = p_room AND user_id = v_uid;
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF v_room.status <> 'open' THEN RETURN jsonb_build_object('status', 'ended'); END IF;
  WITH taken AS (DELETE FROM call_signals WHERE room_id = p_room AND to_user = v_uid RETURNING id, from_user, kind, payload)
  SELECT coalesce(jsonb_agg(jsonb_build_object('from', from_user, 'kind', kind, 'payload', payload) ORDER BY id), '[]'::jsonb) INTO v_signals FROM taken;
  SELECT coalesce(jsonb_agg(jsonb_build_object(
      'user_id', user_id, 'session', session, 'display_name', display_name, 'avatar_url', avatar_url, 'role', role,
      'mic_on', mic_on, 'can_speak', can_speak, 'hand_raised_at', hand_raised_at, 'joined_at', joined_at) ORDER BY joined_at), '[]'::jsonb)
    INTO v_people FROM call_participants WHERE room_id = p_room AND seen_at > now() - interval '12 seconds';
  RETURN jsonb_build_object('status', 'open', 'title', v_room.title, 'code', v_room.code, 'owner_id', v_room.owner_id,
    'muted_all', v_room.muted_all, 'participants', v_people, 'signals', v_signals);
END $$;

CREATE FUNCTION public.set_call_state(p_room uuid, p_mic boolean, p_hand boolean)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_room call_rooms; v_mic boolean;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  SELECT * INTO v_room FROM call_rooms WHERE id = p_room AND status = 'open';
  IF NOT FOUND THEN RETURN false; END IF;
  UPDATE call_participants SET
    mic_on = CASE WHEN p_mic IS NULL THEN mic_on ELSE p_mic AND (role = 'host' OR NOT v_room.muted_all OR can_speak) END,
    hand_raised_at = CASE WHEN p_hand IS NULL THEN hand_raised_at WHEN NOT p_hand THEN NULL ELSE coalesce(hand_raised_at, now()) END,
    seen_at = now()
  WHERE room_id = p_room AND user_id = v_uid RETURNING mic_on INTO v_mic;
  RETURN coalesce(v_mic, false);
END $$;

CREATE FUNCTION public.send_call_signal(p_room uuid, p_to uuid, p_kind text, p_payload jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  IF p_kind NOT IN ('offer', 'answer') OR p_payload IS NULL OR pg_column_size(p_payload) > 60000 THEN RETURN false; END IF;
  IF NOT EXISTS (SELECT 1 FROM call_rooms WHERE id = p_room AND status = 'open') THEN RETURN false; END IF;
  IF (SELECT count(*) FROM call_participants WHERE room_id = p_room AND user_id IN (v_uid, p_to)) < 2 OR v_uid = p_to THEN RETURN false; END IF;
  DELETE FROM call_signals WHERE room_id = p_room AND created_at < now() - interval '2 minutes';
  INSERT INTO call_signals (room_id, from_user, to_user, kind, payload) VALUES (p_room, v_uid, p_to, p_kind, p_payload);
  RETURN true;
END $$;

CREATE FUNCTION public.moderate_call(p_room uuid, p_action text, p_user uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  IF NOT EXISTS (SELECT 1 FROM call_rooms WHERE id = p_room AND owner_id = v_uid AND status = 'open') THEN RETURN false; END IF;
  IF p_action = 'mute_all' THEN
    UPDATE call_rooms SET muted_all = true WHERE id = p_room;
    UPDATE call_participants SET mic_on = false, can_speak = false WHERE room_id = p_room AND role <> 'host';
  ELSIF p_action = 'open_all' THEN
    UPDATE call_rooms SET muted_all = false WHERE id = p_room;
    UPDATE call_participants SET can_speak = false WHERE room_id = p_room;
  ELSIF p_action = 'grant' THEN
    UPDATE call_participants SET can_speak = true, mic_on = true, hand_raised_at = NULL WHERE room_id = p_room AND user_id = p_user;
  ELSIF p_action = 'revoke' THEN
    UPDATE call_participants SET can_speak = false, mic_on = false, hand_raised_at = NULL WHERE room_id = p_room AND user_id = p_user AND role <> 'host';
  ELSIF p_action = 'end' THEN
    UPDATE call_rooms SET status = 'ended', ended_at = now() WHERE id = p_room;
    DELETE FROM call_signals WHERE room_id = p_room;
  ELSE
    RETURN false;
  END IF;
  RETURN true;
END $$;

CREATE FUNCTION public.leave_call(p_room uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RETURN false; END IF;
  UPDATE call_participants SET seen_at = now() - interval '1 hour', mic_on = false, hand_raised_at = NULL, can_speak = false
    WHERE room_id = p_room AND user_id = v_uid;
  DELETE FROM call_signals WHERE room_id = p_room AND (to_user = v_uid OR from_user = v_uid);
  RETURN true;
END $$;

CREATE FUNCTION public.list_open_calls()
RETURNS TABLE (id uuid, title text, code text, host_name text, people integer, created_at timestamptz, mine boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT r.id, r.title, r.code,
    coalesce((SELECT p.display_name FROM call_participants p WHERE p.room_id = r.id AND p.role = 'host'), ''),
    (SELECT count(*)::integer FROM call_participants p WHERE p.room_id = r.id AND p.seen_at > now() - interval '12 seconds'),
    r.created_at, r.owner_id = auth.uid()
  FROM call_rooms r
  WHERE auth.uid() IS NOT NULL AND r.status = 'open' AND r.listed
    AND EXISTS (SELECT 1 FROM call_participants p WHERE p.room_id = r.id AND p.seen_at > now() - interval '30 seconds')
  ORDER BY r.created_at DESC LIMIT 50;
$$;

REVOKE EXECUTE ON FUNCTION public.create_call_room(text, boolean), public.join_call(text, text, text), public.call_sync(uuid),
  public.set_call_state(uuid, boolean, boolean), public.send_call_signal(uuid, uuid, text, jsonb),
  public.moderate_call(uuid, text, uuid), public.leave_call(uuid), public.list_open_calls() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.create_call_room(text, boolean), public.join_call(text, text, text), public.call_sync(uuid),
  public.set_call_state(uuid, boolean, boolean), public.send_call_signal(uuid, uuid, text, jsonb),
  public.moderate_call(uuid, text, uuid), public.leave_call(uuid), public.list_open_calls() TO authenticated, service_role;
-- ===== sql/0020_call_remove_participant.sql =====
ALTER TABLE public.call_participants ADD COLUMN removed boolean NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION public.call_sync(p_room uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_room call_rooms; v_signals jsonb; v_people jsonb; v_removed boolean;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  SELECT * INTO v_room FROM call_rooms WHERE id = p_room;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT removed INTO v_removed FROM call_participants WHERE room_id = p_room AND user_id = v_uid;
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF v_room.status <> 'open' THEN RETURN jsonb_build_object('status', 'ended'); END IF;
  IF v_removed THEN RETURN jsonb_build_object('status', 'removed'); END IF;
  UPDATE call_participants SET seen_at = now() WHERE room_id = p_room AND user_id = v_uid;
  WITH taken AS (DELETE FROM call_signals WHERE room_id = p_room AND to_user = v_uid RETURNING id, from_user, kind, payload)
  SELECT coalesce(jsonb_agg(jsonb_build_object('from', from_user, 'kind', kind, 'payload', payload) ORDER BY id), '[]'::jsonb) INTO v_signals FROM taken;
  SELECT coalesce(jsonb_agg(jsonb_build_object(
      'user_id', user_id, 'session', session, 'display_name', display_name, 'avatar_url', avatar_url, 'role', role,
      'mic_on', mic_on, 'can_speak', can_speak, 'hand_raised_at', hand_raised_at, 'joined_at', joined_at) ORDER BY joined_at), '[]'::jsonb)
    INTO v_people FROM call_participants WHERE room_id = p_room AND NOT removed AND seen_at > now() - interval '12 seconds';
  RETURN jsonb_build_object('status', 'open', 'title', v_room.title, 'code', v_room.code, 'owner_id', v_room.owner_id,
    'muted_all', v_room.muted_all, 'participants', v_people, 'signals', v_signals);
END $$;

CREATE OR REPLACE FUNCTION public.join_call(p_code text, p_name text, p_avatar text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_room call_rooms; v_name text := left(btrim(coalesce(p_name, '')), 80); v_avatar text := nullif(left(coalesce(p_avatar, ''), 500), '');
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  SELECT * INTO v_room FROM call_rooms WHERE code = upper(btrim(coalesce(p_code, ''))) AND status = 'open';
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF v_avatar IS NOT NULL AND v_avatar !~ '^https://' THEN v_avatar := NULL; END IF;
  IF (SELECT count(*) FROM call_participants WHERE room_id = v_room.id AND user_id <> v_uid AND NOT removed AND seen_at > now() - interval '12 seconds') >= 30 THEN
    RAISE EXCEPTION 'call_full';
  END IF;
  INSERT INTO call_participants (room_id, user_id, display_name, avatar_url, role)
  VALUES (v_room.id, v_uid, coalesce(nullif(v_name, ''), 'Fidèle'), v_avatar, CASE WHEN v_room.owner_id = v_uid THEN 'host' ELSE 'member' END)
  ON CONFLICT (room_id, user_id) DO UPDATE SET display_name = EXCLUDED.display_name, avatar_url = EXCLUDED.avatar_url,
    session = gen_random_uuid(), mic_on = false, can_speak = false, hand_raised_at = NULL, removed = false, seen_at = now();
  DELETE FROM call_signals WHERE room_id = v_room.id AND (to_user = v_uid OR from_user = v_uid);
  RETURN v_room.id;
END $$;

CREATE OR REPLACE FUNCTION public.set_call_state(p_room uuid, p_mic boolean, p_hand boolean)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_room call_rooms; v_mic boolean;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  SELECT * INTO v_room FROM call_rooms WHERE id = p_room AND status = 'open';
  IF NOT FOUND THEN RETURN false; END IF;
  UPDATE call_participants SET
    mic_on = CASE WHEN p_mic IS NULL THEN mic_on ELSE p_mic AND (role = 'host' OR NOT v_room.muted_all OR can_speak) END,
    hand_raised_at = CASE WHEN p_hand IS NULL THEN hand_raised_at WHEN NOT p_hand THEN NULL ELSE coalesce(hand_raised_at, now()) END,
    seen_at = now()
  WHERE room_id = p_room AND user_id = v_uid AND NOT removed RETURNING mic_on INTO v_mic;
  RETURN coalesce(v_mic, false);
END $$;

CREATE OR REPLACE FUNCTION public.send_call_signal(p_room uuid, p_to uuid, p_kind text, p_payload jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  IF p_kind NOT IN ('offer', 'answer') OR p_payload IS NULL OR pg_column_size(p_payload) > 60000 THEN RETURN false; END IF;
  IF NOT EXISTS (SELECT 1 FROM call_rooms WHERE id = p_room AND status = 'open') THEN RETURN false; END IF;
  IF (SELECT count(*) FROM call_participants WHERE room_id = p_room AND NOT removed AND user_id IN (v_uid, p_to)) < 2 OR v_uid = p_to THEN RETURN false; END IF;
  DELETE FROM call_signals WHERE room_id = p_room AND created_at < now() - interval '2 minutes';
  INSERT INTO call_signals (room_id, from_user, to_user, kind, payload) VALUES (p_room, v_uid, p_to, p_kind, p_payload);
  RETURN true;
END $$;

CREATE OR REPLACE FUNCTION public.moderate_call(p_room uuid, p_action text, p_user uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  IF NOT EXISTS (SELECT 1 FROM call_rooms WHERE id = p_room AND owner_id = v_uid AND status = 'open') THEN RETURN false; END IF;
  IF p_action = 'mute_all' THEN
    UPDATE call_rooms SET muted_all = true WHERE id = p_room;
    UPDATE call_participants SET mic_on = false, can_speak = false WHERE room_id = p_room AND role <> 'host';
  ELSIF p_action = 'open_all' THEN
    UPDATE call_rooms SET muted_all = false WHERE id = p_room;
    UPDATE call_participants SET can_speak = false WHERE room_id = p_room;
  ELSIF p_action = 'grant' THEN
    UPDATE call_participants SET can_speak = true, mic_on = true, hand_raised_at = NULL WHERE room_id = p_room AND user_id = p_user AND NOT removed;
  ELSIF p_action = 'revoke' THEN
    UPDATE call_participants SET can_speak = false, mic_on = false, hand_raised_at = NULL WHERE room_id = p_room AND user_id = p_user AND role <> 'host';
  ELSIF p_action = 'lower' THEN
    UPDATE call_participants SET hand_raised_at = NULL WHERE room_id = p_room AND user_id = p_user;
  ELSIF p_action = 'kick' THEN
    UPDATE call_participants SET removed = true, can_speak = false, mic_on = false, hand_raised_at = NULL, seen_at = now() - interval '1 hour'
      WHERE room_id = p_room AND user_id = p_user AND role <> 'host';
    IF NOT FOUND THEN RETURN false; END IF;
    DELETE FROM call_signals WHERE room_id = p_room AND (to_user = p_user OR from_user = p_user);
  ELSIF p_action = 'end' THEN
    UPDATE call_rooms SET status = 'ended', ended_at = now() WHERE id = p_room;
    DELETE FROM call_signals WHERE room_id = p_room;
  ELSE
    RETURN false;
  END IF;
  RETURN true;
END $$;

CREATE OR REPLACE FUNCTION public.list_open_calls()
RETURNS TABLE (id uuid, title text, code text, host_name text, people integer, created_at timestamptz, mine boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT r.id, r.title, r.code,
    coalesce((SELECT p.display_name FROM call_participants p WHERE p.room_id = r.id AND p.role = 'host'), ''),
    (SELECT count(*)::integer FROM call_participants p WHERE p.room_id = r.id AND NOT p.removed AND p.seen_at > now() - interval '12 seconds'),
    r.created_at, r.owner_id = auth.uid()
  FROM call_rooms r
  WHERE auth.uid() IS NOT NULL AND r.status = 'open' AND r.listed
    AND EXISTS (SELECT 1 FROM call_participants p WHERE p.room_id = r.id AND NOT p.removed AND p.seen_at > now() - interval '30 seconds')
  ORDER BY r.created_at DESC LIMIT 50;
$$;
-- ===== sql/0021_call_removed_stays_blocked.sql =====
CREATE OR REPLACE FUNCTION public.join_call(p_code text, p_name text, p_avatar text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_room call_rooms; v_name text := left(btrim(coalesce(p_name, '')), 80); v_avatar text := nullif(left(coalesce(p_avatar, ''), 500), '');
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  SELECT * INTO v_room FROM call_rooms WHERE code = upper(btrim(coalesce(p_code, ''))) AND status = 'open';
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF EXISTS (SELECT 1 FROM call_participants WHERE room_id = v_room.id AND user_id = v_uid AND removed) THEN
    RAISE EXCEPTION 'call_removed';
  END IF;
  IF v_avatar IS NOT NULL AND v_avatar !~ '^https://' THEN v_avatar := NULL; END IF;
  IF (SELECT count(*) FROM call_participants WHERE room_id = v_room.id AND user_id <> v_uid AND NOT removed AND seen_at > now() - interval '12 seconds') >= 30 THEN
    RAISE EXCEPTION 'call_full';
  END IF;
  INSERT INTO call_participants (room_id, user_id, display_name, avatar_url, role)
  VALUES (v_room.id, v_uid, coalesce(nullif(v_name, ''), 'Fidèle'), v_avatar, CASE WHEN v_room.owner_id = v_uid THEN 'host' ELSE 'member' END)
  ON CONFLICT (room_id, user_id) DO UPDATE SET display_name = EXCLUDED.display_name, avatar_url = EXCLUDED.avatar_url,
    session = gen_random_uuid(), mic_on = false, can_speak = false, hand_raised_at = NULL, seen_at = now();
  DELETE FROM call_signals WHERE room_id = v_room.id AND (to_user = v_uid OR from_user = v_uid);
  RETURN v_room.id;
END $$;
-- ===== sql/0022_call_tribune_500.sql =====
ALTER TABLE public.call_participants ADD COLUMN seq bigint GENERATED ALWAYS AS IDENTITY;
ALTER TABLE public.call_participants ADD COLUMN parent_id uuid;
CREATE INDEX call_participants_parent_idx ON public.call_participants (room_id, parent_id);

-- Who relays the sound to p_user: the moderator first, then earlier arrivals, at most 5 listeners each.
-- A relay always comes before its listener in (moderator, arrival order), so the chain can never loop.
CREATE FUNCTION public.call_pick_parent(p_room uuid, p_user uuid, p_avoid uuid)
RETURNS uuid LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path = public AS $$
  WITH me AS (SELECT seq, role FROM call_participants WHERE room_id = p_room AND user_id = p_user),
  live AS (SELECT user_id, seq, role, parent_id FROM call_participants
           WHERE room_id = p_room AND NOT removed AND seen_at > now() - interval '20 seconds'),
  load AS (SELECT parent_id, count(*) AS n FROM live WHERE parent_id IS NOT NULL AND user_id <> p_user GROUP BY parent_id)
  SELECT c.user_id FROM live c CROSS JOIN me LEFT JOIN load l ON l.parent_id = c.user_id
  WHERE me.role <> 'host' AND c.user_id <> p_user AND (p_avoid IS NULL OR c.user_id <> p_avoid)
    AND (c.role = 'host' OR c.seq < me.seq)
  ORDER BY (coalesce(l.n, 0) >= 5), CASE WHEN coalesce(l.n, 0) >= 5 THEN l.n ELSE 0 END, (c.role = 'host') DESC, c.seq
  LIMIT 1;
$$;
REVOKE EXECUTE ON FUNCTION public.call_pick_parent(uuid, uuid, uuid) FROM public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.join_call(p_code text, p_name text, p_avatar text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_room call_rooms; v_name text := left(btrim(coalesce(p_name, '')), 80); v_avatar text := nullif(left(coalesce(p_avatar, ''), 500), '');
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  SELECT * INTO v_room FROM call_rooms WHERE code = upper(btrim(coalesce(p_code, ''))) AND status = 'open' FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF EXISTS (SELECT 1 FROM call_participants WHERE room_id = v_room.id AND user_id = v_uid AND removed) THEN
    RAISE EXCEPTION 'call_removed';
  END IF;
  IF v_avatar IS NOT NULL AND v_avatar !~ '^https://' THEN v_avatar := NULL; END IF;
  IF (SELECT count(*) FROM call_participants WHERE room_id = v_room.id AND user_id <> v_uid AND NOT removed AND seen_at > now() - interval '20 seconds') >= 500 THEN
    RAISE EXCEPTION 'call_full';
  END IF;
  INSERT INTO call_participants (room_id, user_id, display_name, avatar_url, role)
  VALUES (v_room.id, v_uid, coalesce(nullif(v_name, ''), 'Fidèle'), v_avatar, CASE WHEN v_room.owner_id = v_uid THEN 'host' ELSE 'member' END)
  ON CONFLICT (room_id, user_id) DO UPDATE SET display_name = EXCLUDED.display_name, avatar_url = EXCLUDED.avatar_url,
    session = gen_random_uuid(), mic_on = false, can_speak = false, hand_raised_at = NULL, seen_at = now();
  UPDATE call_participants SET parent_id = call_pick_parent(v_room.id, v_uid, NULL) WHERE room_id = v_room.id AND user_id = v_uid;
  DELETE FROM call_signals WHERE room_id = v_room.id AND (to_user = v_uid OR from_user = v_uid);
  RETURN v_room.id;
END $$;

DROP FUNCTION public.call_sync(uuid);
CREATE FUNCTION public.call_sync(p_room uuid, p_avoid uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_room call_rooms; v_me call_participants; v_signals jsonb; v_people jsonb;
  v_children jsonb; v_parent jsonb; v_total integer; v_alive boolean; v_new uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  SELECT * INTO v_room FROM call_rooms WHERE id = p_room;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT * INTO v_me FROM call_participants WHERE room_id = p_room AND user_id = v_uid;
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF v_room.status <> 'open' THEN RETURN jsonb_build_object('status', 'ended'); END IF;
  IF v_me.removed THEN RETURN jsonb_build_object('status', 'removed'); END IF;
  UPDATE call_participants SET seen_at = now() WHERE room_id = p_room AND user_id = v_uid;

  IF v_me.role <> 'host' THEN
    v_alive := v_me.parent_id IS NOT NULL AND EXISTS (SELECT 1 FROM call_participants
      WHERE room_id = p_room AND user_id = v_me.parent_id AND NOT removed AND seen_at > now() - interval '20 seconds');
    IF NOT v_alive OR (p_avoid IS NOT NULL AND v_me.parent_id = p_avoid) THEN
      v_new := call_pick_parent(p_room, v_uid, p_avoid);
      IF v_new IS NULL AND v_alive THEN v_new := v_me.parent_id; END IF;
      IF v_new IS DISTINCT FROM v_me.parent_id THEN
        UPDATE call_participants SET parent_id = v_new WHERE room_id = p_room AND user_id = v_uid;
        v_me.parent_id := v_new;
      END IF;
    END IF;
    SELECT jsonb_build_object('user_id', user_id, 'session', session) INTO v_parent
      FROM call_participants WHERE room_id = p_room AND user_id = v_me.parent_id;
  END IF;

  WITH taken AS (DELETE FROM call_signals WHERE room_id = p_room AND to_user = v_uid RETURNING id, from_user, kind, payload)
  SELECT coalesce(jsonb_agg(jsonb_build_object('from', from_user, 'kind', kind, 'payload', payload) ORDER BY id), '[]'::jsonb) INTO v_signals FROM taken;

  SELECT count(*)::integer INTO v_total FROM call_participants
    WHERE room_id = p_room AND NOT removed AND seen_at > now() - interval '20 seconds';
  SELECT coalesce(jsonb_agg(jsonb_build_object('user_id', user_id, 'session', session)), '[]'::jsonb) INTO v_children
    FROM call_participants WHERE room_id = p_room AND parent_id = v_uid AND NOT removed AND seen_at > now() - interval '20 seconds';

  -- The stage, raised hands and the caller always travel; the silent audience is capped so 500 phones stay light.
  SELECT coalesce(jsonb_agg(jsonb_build_object(
      'user_id', user_id, 'session', session, 'display_name', display_name, 'avatar_url', avatar_url, 'role', role,
      'mic_on', mic_on, 'can_speak', can_speak, 'hand_raised_at', hand_raised_at, 'joined_at', joined_at) ORDER BY seq), '[]'::jsonb)
    INTO v_people
    FROM (SELECT p.*, (p.role = 'host' OR p.mic_on OR p.hand_raised_at IS NOT NULL) AS featured,
            row_number() OVER (PARTITION BY (p.role = 'host' OR p.mic_on OR p.hand_raised_at IS NOT NULL) ORDER BY p.seq) AS rn
          FROM call_participants p
          WHERE p.room_id = p_room AND NOT p.removed AND p.seen_at > now() - interval '20 seconds') s
    WHERE s.user_id = v_uid OR s.rn <= CASE WHEN s.featured THEN 150 ELSE 60 END;

  RETURN jsonb_build_object('status', 'open', 'title', v_room.title, 'code', v_room.code, 'owner_id', v_room.owner_id,
    'muted_all', v_room.muted_all, 'total', v_total, 'participants', v_people, 'parent', v_parent, 'children', v_children, 'signals', v_signals);
END $$;
REVOKE EXECUTE ON FUNCTION public.call_sync(uuid, uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.call_sync(uuid, uuid) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.set_call_state(p_room uuid, p_mic boolean, p_hand boolean)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_room call_rooms; v_mic boolean; v_full boolean;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  SELECT * INTO v_room FROM call_rooms WHERE id = p_room AND status = 'open';
  IF NOT FOUND THEN RETURN false; END IF;
  v_full := (SELECT count(*) FROM call_participants WHERE room_id = p_room AND user_id <> v_uid AND role <> 'host'
    AND mic_on AND NOT removed AND seen_at > now() - interval '20 seconds') >= 8;
  UPDATE call_participants SET
    mic_on = CASE WHEN p_mic IS NULL THEN mic_on
      ELSE p_mic AND (role = 'host' OR ((NOT v_room.muted_all OR can_speak) AND (mic_on OR NOT v_full))) END,
    hand_raised_at = CASE WHEN p_hand IS NULL THEN hand_raised_at WHEN NOT p_hand THEN NULL ELSE coalesce(hand_raised_at, now()) END,
    seen_at = now()
  WHERE room_id = p_room AND user_id = v_uid AND NOT removed RETURNING mic_on INTO v_mic;
  RETURN coalesce(v_mic, false);
END $$;

CREATE OR REPLACE FUNCTION public.moderate_call(p_room uuid, p_action text, p_user uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'auth_required'; END IF;
  IF NOT EXISTS (SELECT 1 FROM call_rooms WHERE id = p_room AND owner_id = v_uid AND status = 'open') THEN RETURN false; END IF;
  IF p_action = 'mute_all' THEN
    UPDATE call_rooms SET muted_all = true WHERE id = p_room;
    UPDATE call_participants SET mic_on = false, can_speak = false WHERE room_id = p_room AND role <> 'host';
  ELSIF p_action = 'open_all' THEN
    UPDATE call_rooms SET muted_all = false WHERE id = p_room;
    UPDATE call_participants SET can_speak = false WHERE room_id = p_room;
  ELSIF p_action = 'grant' THEN
    IF (SELECT count(*) FROM call_participants WHERE room_id = p_room AND user_id <> p_user AND role <> 'host'
        AND mic_on AND NOT removed AND seen_at > now() - interval '20 seconds') >= 8 THEN RETURN false; END IF;
    UPDATE call_participants SET can_speak = true, mic_on = true, hand_raised_at = NULL WHERE room_id = p_room AND user_id = p_user AND NOT removed;
  ELSIF p_action = 'revoke' THEN
    UPDATE call_participants SET can_speak = false, mic_on = false, hand_raised_at = NULL WHERE room_id = p_room AND user_id = p_user AND role <> 'host';
  ELSIF p_action = 'lower' THEN
    UPDATE call_participants SET hand_raised_at = NULL WHERE room_id = p_room AND user_id = p_user;
  ELSIF p_action = 'kick' THEN
    UPDATE call_participants SET removed = true, can_speak = false, mic_on = false, hand_raised_at = NULL, seen_at = now() - interval '1 hour'
      WHERE room_id = p_room AND user_id = p_user AND role <> 'host';
    IF NOT FOUND THEN RETURN false; END IF;
    DELETE FROM call_signals WHERE room_id = p_room AND (to_user = p_user OR from_user = p_user);
  ELSIF p_action = 'end' THEN
    UPDATE call_rooms SET status = 'ended', ended_at = now() WHERE id = p_room;
    DELETE FROM call_signals WHERE room_id = p_room;
  ELSE
    RETURN false;
  END IF;
  RETURN true;
END $$;
