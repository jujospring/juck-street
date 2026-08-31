-- Example chart of accounts with fictional data.
-- db/seeds/local.sql mirrors this structure with real accounts and is gitignored.
--
-- Run: docker compose exec -T postgres-db psql -U {username} -d {database} < db/seeds/example.sql

BEGIN;

-- 1. institutions -----------------------------------------------------------
INSERT INTO institution (name, kind) VALUES
    ('Example Bank',      'bank'),
    ('Example Savings',   'bank'),
    ('Example Brokerage', 'brokerage'),
    ('Example Payroll',   'payroll'),
    ('Example Card',      'card_issuer')
ON CONFLICT (name) DO NOTHING;

-- 2. root accounts ----------------------------------------------------------
-- Plain VALUES: the target column type is known, so 'asset' coerces to
-- account_class without a cast.
INSERT INTO account (name, slug, class, kind) VALUES
    ('Assets',      'asset',     'asset',     'group'),
    ('Liabilities', 'liability', 'liability', 'group'),
    ('Income',      'income',    'income',    'group'),
    ('Expenses',    'expense',   'expense',   'group'),
    ('Equity',      'equity',    'equity',    'group')
ON CONFLICT (slug) DO NOTHING;

-- 3. level-2 group nodes ----------------------------------------------------
-- Summary accounts: never posted to, they exist for rollup. kind='group' is
-- the marker. Standalone VALUES has no target column, so class needs a cast.
INSERT INTO account (parent_id, name, slug, class, kind)
SELECT p.id, v.name, v.slug, v.class::account_class, v.kind
FROM (VALUES
    ('asset',     'Cash',        'asset:cash',       'asset',     'group'),
    ('asset',     'Investments', 'asset:invest',     'asset',     'group'),
    ('asset',     'Retirement',  'asset:retirement', 'asset',     'group'),
    ('liability', 'Cards',       'liability:card',   'liability', 'group'),
    ('expense',   'Taxes',       'expense:tax',      'expense',   'group')
) AS v(parent_slug, name, slug, class, kind)
JOIN account p ON p.slug = v.parent_slug
ON CONFLICT (slug) DO NOTHING;

-- 4. level-2 leaves: income and equity --------------------------------------
-- is_employer_funded on the match is what lets the savings rate be computed
-- with or without employer money.
INSERT INTO account (parent_id, name, slug, class, kind, is_employer_funded)
SELECT p.id, v.name, v.slug, v.class::account_class, v.kind, v.employer_funded
FROM (VALUES
    ('income', 'Salary',           'income:salary',         'income', 'salary',         false),
    ('income', 'Employer Match',   'income:employer-match', 'income', 'employer_match', true),
    ('income', 'Interest',         'income:interest',       'income', 'interest',       false),
    ('income', 'Dividends',        'income:dividend',       'income', 'dividend',       false),
    ('equity', 'Opening Balances', 'equity:opening',        'equity', 'opening',        false)
) AS v(parent_slug, name, slug, class, kind, employer_funded)
JOIN account p ON p.slug = v.parent_slug
ON CONFLICT (slug) DO NOTHING;

-- 5. level-3 group ----------------------------------------------------------
INSERT INTO account (parent_id, name, slug, class, kind)
SELECT p.id, v.name, v.slug, v.class::account_class, v.kind
FROM (VALUES
    ('expense:tax', 'California', 'expense:tax:ca', 'expense', 'group')
) AS v(parent_slug, name, slug, class, kind)
JOIN account p ON p.slug = v.parent_slug
ON CONFLICT (slug) DO NOTHING;

-- 6. real accounts: institutions and reporting flags ------------------------
-- NULL::text on the first row gives tax_treatment a type, VALUES infers each
-- column from row one only.
INSERT INTO account (parent_id, institution_id, name, slug, class, kind,
                     counts_as_savings, counts_as_net_worth, is_pretax,
                     tax_treatment, opened_on)
SELECT p.id, i.id, v.name, v.slug, v.class::account_class, v.kind,
       v.savings, v.net_worth, v.pretax, v.tax_treatment, v.opened_on
FROM (VALUES
    ('asset:cash',       'Example Bank',      'Checking',
        'asset:cash:checking',    'asset',     'checking',
        false, true,  false, NULL::text,     DATE '2026-01-01'),
    ('asset:cash',       'Example Savings',   'High-Yield Savings',
        'asset:cash:savings',     'asset',     'savings',
        true,  true,  false, NULL,           DATE '2026-01-01'),
    ('asset:invest',     'Example Brokerage', 'Taxable Brokerage',
        'asset:invest:taxable',   'asset',     'brokerage_taxable',
        true,  true,  false, 'taxable',      DATE '2026-01-01'),
    ('asset:retirement', 'Example Payroll',   '401(k)',
        'asset:retirement:401k',  'asset',     '401k',
        true,  true,  true,  'tax_deferred', DATE '2026-01-01'),
    ('liability:card',   'Example Card',      'Primary Card',
        'liability:card:primary', 'liability', 'credit_card',
        false, true,  false, NULL,           DATE '2026-01-01')
) AS v(parent_slug, inst, name, slug, class, kind,
       savings, net_worth, pretax, tax_treatment, opened_on)
JOIN account p          ON p.slug = v.parent_slug
LEFT JOIN institution i ON i.name = v.inst
ON CONFLICT (slug) DO NOTHING;

-- 7. federal tax leaves -----------------------------------------------------
-- kind='tax' is load-bearing: v_savings_rate identifies tax expense with it.
INSERT INTO account (parent_id, name, slug, class, kind)
SELECT p.id, v.name, v.slug, v.class::account_class, v.kind
FROM (VALUES
    ('expense:tax', 'Federal Income Tax', 'expense:tax:federal',         'expense', 'tax'),
    ('expense:tax', 'Social Security',    'expense:tax:social-security', 'expense', 'tax'),
    ('expense:tax', 'Medicare',           'expense:tax:medicare',        'expense', 'tax')
) AS v(parent_slug, name, slug, class, kind)
JOIN account p ON p.slug = v.parent_slug
ON CONFLICT (slug) DO NOTHING;

-- 8. level-4 state tax leaves -----------------------------------------------
INSERT INTO account (parent_id, name, slug, class, kind)
SELECT p.id, v.name, v.slug, v.class::account_class, v.kind
FROM (VALUES
    ('expense:tax:ca', 'CA Income Tax', 'expense:tax:ca:income', 'expense', 'tax'),
    ('expense:tax:ca', 'CA SDI',        'expense:tax:ca:sdi',    'expense', 'tax')
) AS v(parent_slug, name, slug, class, kind)
JOIN account p ON p.slug = v.parent_slug
ON CONFLICT (slug) DO NOTHING;

COMMIT;

-- verification --------------------------------------------------------------
-- A typo in parent_slug drops the row silently: the JOIN doesn't match,
-- and ON CONFLICT hides a partial re-run.
SELECT count(*) AS accounts        FROM account;                        -- expect 26
SELECT count(*) AS institutions    FROM institution;                    -- expect 5
SELECT count(*) AS roots           FROM account WHERE parent_id IS NULL;-- expect 5
SELECT count(*) AS tax_accounts    FROM account WHERE kind = 'tax';     -- expect 5
SELECT count(*) AS orphaned_leaves FROM account a
  WHERE a.parent_id IS NULL AND a.kind <> 'group';                      -- expect 0
