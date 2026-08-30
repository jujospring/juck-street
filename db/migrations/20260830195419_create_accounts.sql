-- migrate:up
CREATE TYPE account_class AS ENUM ('asset','liability','income','expense','equity');

CREATE FUNCTION set_updated_at() RETURNS trigger AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TABLE institution (
    id                      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name                    text NOT NULL UNIQUE,
    kind                    text,
    created_at              timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE account (
    id                      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    parent_id               bigint REFERENCES account(id),   -- Expense:Tax:CA:SDI
    institution_id          bigint REFERENCES institution(id),
    name                    text NOT NULL,
    slug                    text NOT NULL UNIQUE,
    class                   account_class NOT NULL,
    kind                    text NOT NULL,      -- checking | 401k | credit_card | salary | tax ...
    currency                text NOT NULL DEFAULT 'USD',

    -- reporting flags
    counts_as_savings       boolean NOT NULL DEFAULT false,
    counts_as_net_worth     boolean NOT NULL DEFAULT false,
    is_pretax               boolean NOT NULL DEFAULT false,
    is_employer_funded      boolean NOT NULL DEFAULT false,
    tax_treatment           text,                            -- taxable | tax_deferred | tax_free

    -- how this account's value is established, 'derived' is the default and the goal
    valuation_method        text NOT NULL DEFAULT 'derived',

    opened_on               date,                            -- NULL = not open yet
    closed_on               date,
    created_at              timestamptz NOT NULL DEFAULT now(),
    updated_at              timestamptz NOT NULL DEFAULT now(),
    CHECK (closed_on IS NULL OR opened_on IS NULL OR closed_on >= opened_on),
    CONSTRAINT account_valuation_method_check
        CHECK (valuation_method IN ('derived','snapshot')),
    CONSTRAINT account_tax_treatment_check
        CHECK (tax_treatment IN ('taxable','tax_deferred','tax_free'))
);

CREATE TRIGGER account_set_updated_at
    BEFORE UPDATE ON account
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE INDEX ON account (institution_id);
CREATE INDEX ON account (parent_id);

-- migrate:down
DROP TABLE account;
DROP TABLE institution;
DROP FUNCTION set_updated_at();
DROP TYPE account_class;
