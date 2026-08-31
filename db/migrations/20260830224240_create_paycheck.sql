-- migrate:up
CREATE TABLE paycheck (
    id                      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    journal_entry_id        bigint NOT NULL UNIQUE REFERENCES journal_entry(id) ON DELETE CASCADE,
    employer_id             bigint REFERENCES institution(id),
    period_start            date NOT NULL,
    period_end              date NOT NULL,
    sequence_no             int,
    CHECK (period_end >= period_start),
    EXCLUDE USING gist (
        employer_id WITH =,
        daterange(period_start, period_end, '[]') WITH &&
    )
);


-- migrate:down
DROP TABLE paycheck;
