-- migrate:up
CREATE TYPE journal_source AS ENUM ('manual', 'import', 'derived');
CREATE TYPE journal_status AS ENUM ('pending', 'cleared', 'reconciled', 'void');

CREATE FUNCTION assert_journal_entry_balances() RETURNS trigger AS $$
DECLARE
    imbalance numeric(16, 2);
    je_id bigint := COALESCE(NEW.journal_entry_id, OLD.journal_entry_id);
BEGIN
    SELECT COALESCE(SUM(amount), 0) INTO imbalance
        FROM posting WHERE journal_entry_id = je_id;

    IF imbalance <> 0 THEN
        RAISE EXCEPTION 'journal entry % does not balance: off by %', je_id, imbalance;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TABLE journal_entry (
    id                      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    occurred_on             date NOT NULL,
    payee                   text,
    memo                    text,
    source                  journal_source NOT NULL DEFAULT 'manual',
    status                  journal_status NOT NULL DEFAULT 'cleared',
    created_at              timestamptz NOT NULL DEFAULT now(),
    updated_at              timestamptz NOT NULL DEFAULT now()
);

CREATE TRIGGER journal_entry_set_updated_at
    BEFORE UPDATE ON journal_entry
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE TABLE posting (
    id                      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    journal_entry_id        bigint NOT NULL REFERENCES journal_entry(id) ON DELETE CASCADE,
    account_id              bigint NOT NULL REFERENCES account(id),
    amount                  numeric(16, 2) NOT NULL,
    memo                    text,
    CHECK (amount <> 0)
);

CREATE CONSTRAINT TRIGGER posting_balances
    AFTER INSERT OR UPDATE OR DELETE ON posting
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW
    EXECUTE FUNCTION assert_journal_entry_balances();

CREATE INDEX ON posting (account_id, journal_entry_id);
CREATE INDEX ON posting (journal_entry_id);

-- migrate:down
DROP TABLE posting;
DROP TABLE journal_entry;
DROP FUNCTION assert_journal_entry_balances();
DROP TYPE journal_status;
DROP TYPE journal_source;
