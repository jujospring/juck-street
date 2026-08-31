\restrict dbmate

-- Dumped from database version 18.6 (Debian 18.6-1.pgdg13+2)
-- Dumped by pg_dump version 18.6 (Homebrew)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: btree_gist; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;


--
-- Name: EXTENSION btree_gist; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION btree_gist IS 'support for indexing common datatypes in GiST';


--
-- Name: account_class; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.account_class AS ENUM (
    'asset',
    'liability',
    'income',
    'expense',
    'equity'
);


--
-- Name: journal_source; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.journal_source AS ENUM (
    'manual',
    'import',
    'derived'
);


--
-- Name: journal_status; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.journal_status AS ENUM (
    'pending',
    'cleared',
    'reconciled',
    'void'
);


--
-- Name: assert_journal_entry_balances(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.assert_journal_entry_balances() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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
$$;


--
-- Name: set_updated_at(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.set_updated_at() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: account; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.account (
    id bigint NOT NULL,
    parent_id bigint,
    institution_id bigint,
    name text NOT NULL,
    slug text NOT NULL,
    class public.account_class NOT NULL,
    kind text NOT NULL,
    currency text DEFAULT 'USD'::text NOT NULL,
    counts_as_savings boolean DEFAULT false NOT NULL,
    counts_as_net_worth boolean DEFAULT false NOT NULL,
    is_pretax boolean DEFAULT false NOT NULL,
    is_employer_funded boolean DEFAULT false NOT NULL,
    tax_treatment text,
    valuation_method text DEFAULT 'derived'::text NOT NULL,
    opened_on date,
    closed_on date,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT account_check CHECK (((closed_on IS NULL) OR (opened_on IS NULL) OR (closed_on >= opened_on))),
    CONSTRAINT account_tax_treatment_check CHECK ((tax_treatment = ANY (ARRAY['taxable'::text, 'tax_deferred'::text, 'tax_free'::text]))),
    CONSTRAINT account_valuation_method_check CHECK ((valuation_method = ANY (ARRAY['derived'::text, 'snapshot'::text])))
);


--
-- Name: account_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.account ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.account_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: institution; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.institution (
    id bigint NOT NULL,
    name text NOT NULL,
    kind text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: institution_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.institution ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.institution_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: journal_entry; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.journal_entry (
    id bigint NOT NULL,
    occurred_on date NOT NULL,
    payee text,
    memo text,
    source public.journal_source DEFAULT 'manual'::public.journal_source NOT NULL,
    status public.journal_status DEFAULT 'cleared'::public.journal_status NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: journal_entry_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.journal_entry ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.journal_entry_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: paycheck; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.paycheck (
    id bigint NOT NULL,
    journal_entry_id bigint NOT NULL,
    employer_id bigint,
    period_start date NOT NULL,
    period_end date NOT NULL,
    sequence_no integer,
    CONSTRAINT paycheck_check CHECK ((period_end >= period_start))
);


--
-- Name: paycheck_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.paycheck ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.paycheck_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: posting; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.posting (
    id bigint NOT NULL,
    journal_entry_id bigint NOT NULL,
    account_id bigint NOT NULL,
    amount numeric(16,2) NOT NULL,
    memo text,
    CONSTRAINT posting_amount_check CHECK ((amount <> (0)::numeric))
);


--
-- Name: posting_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.posting ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.posting_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);


--
-- Name: account account_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account
    ADD CONSTRAINT account_pkey PRIMARY KEY (id);


--
-- Name: account account_slug_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account
    ADD CONSTRAINT account_slug_key UNIQUE (slug);


--
-- Name: institution institution_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.institution
    ADD CONSTRAINT institution_name_key UNIQUE (name);


--
-- Name: institution institution_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.institution
    ADD CONSTRAINT institution_pkey PRIMARY KEY (id);


--
-- Name: journal_entry journal_entry_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.journal_entry
    ADD CONSTRAINT journal_entry_pkey PRIMARY KEY (id);


--
-- Name: paycheck paycheck_employer_id_daterange_excl; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paycheck
    ADD CONSTRAINT paycheck_employer_id_daterange_excl EXCLUDE USING gist (employer_id WITH =, daterange(period_start, period_end, '[]'::text) WITH &&);


--
-- Name: paycheck paycheck_journal_entry_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paycheck
    ADD CONSTRAINT paycheck_journal_entry_id_key UNIQUE (journal_entry_id);


--
-- Name: paycheck paycheck_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paycheck
    ADD CONSTRAINT paycheck_pkey PRIMARY KEY (id);


--
-- Name: posting posting_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.posting
    ADD CONSTRAINT posting_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: account_institution_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX account_institution_id_idx ON public.account USING btree (institution_id);


--
-- Name: account_parent_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX account_parent_id_idx ON public.account USING btree (parent_id);


--
-- Name: posting_account_id_journal_entry_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX posting_account_id_journal_entry_id_idx ON public.posting USING btree (account_id, journal_entry_id);


--
-- Name: posting_journal_entry_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX posting_journal_entry_id_idx ON public.posting USING btree (journal_entry_id);


--
-- Name: account account_set_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER account_set_updated_at BEFORE UPDATE ON public.account FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();


--
-- Name: journal_entry journal_entry_set_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER journal_entry_set_updated_at BEFORE UPDATE ON public.journal_entry FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();


--
-- Name: posting posting_balances; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER posting_balances AFTER INSERT OR DELETE OR UPDATE ON public.posting DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.assert_journal_entry_balances();


--
-- Name: account account_institution_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account
    ADD CONSTRAINT account_institution_id_fkey FOREIGN KEY (institution_id) REFERENCES public.institution(id);


--
-- Name: account account_parent_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account
    ADD CONSTRAINT account_parent_id_fkey FOREIGN KEY (parent_id) REFERENCES public.account(id);


--
-- Name: paycheck paycheck_employer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paycheck
    ADD CONSTRAINT paycheck_employer_id_fkey FOREIGN KEY (employer_id) REFERENCES public.institution(id);


--
-- Name: paycheck paycheck_journal_entry_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paycheck
    ADD CONSTRAINT paycheck_journal_entry_id_fkey FOREIGN KEY (journal_entry_id) REFERENCES public.journal_entry(id) ON DELETE CASCADE;


--
-- Name: posting posting_account_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.posting
    ADD CONSTRAINT posting_account_id_fkey FOREIGN KEY (account_id) REFERENCES public.account(id);


--
-- Name: posting posting_journal_entry_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.posting
    ADD CONSTRAINT posting_journal_entry_id_fkey FOREIGN KEY (journal_entry_id) REFERENCES public.journal_entry(id) ON DELETE CASCADE;


--
-- PostgreSQL database dump complete
--

\unrestrict dbmate


--
-- Dbmate schema migrations
--

INSERT INTO public.schema_migrations (version) VALUES
    ('20260830195419'),
    ('20260830215035'),
    ('20260830224233'),
    ('20260830224240');
